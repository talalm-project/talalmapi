require "rails_helper"
require "webmock/rspec"

RSpec.describe "Workspace edge cases", type: :request do
  include_context "authentication_context"
  let(:settings) { "/system/model_settings" }
  let(:embedding) { { endpoint: "http://vectors.test/v1/embeddings", model: "v1" } }
  let(:book) { Notebooks::Save.new(user, "title" => "Test").execute! }
  let(:path) { "/notebooks/#{book.id}" }

  def configure
    stub_request(:post, embedding[:endpoint]).to_return(body: '{"data":[{"embedding":[1.0,2.0]}]}')
    put settings, params: { revision: 0, embedding: embedding }, headers: user_headers, as: :json
    expect(response.status).to eq(200)
    book.reload
  end

  def add_file
    book.notebook_files.create!(name: "Test", filename: "sample.txt", object_key: "doc")
  end

  it "rejects workers finishing after a reindex and recovers abandoned claims" do
    configure
    file = add_file
    allow(Storage).to receive(:read) do
      Notebooks::Files.new(book).reindex
      "stale"
    end
    worker = Notebooks::Worker.new
    worker.run_once
    expect(file.reload.status).to eq("pending")
    expect(file.notebook_vectors.count).to eq(0)
    file.update!(status: "processing", processing_token: SecureRandom.uuid)
    allow(Storage).to receive(:read).and_return("replacement")
    worker.run_once
    expect(file.reload.status).to eq("active")
    expect(file.notebook_vectors.first.text).to eq("replacement")
  end

  it "saves failure status without storing an upstream error body" do
    configure
    file = add_file
    allow(Storage).to receive(:read).and_return("test")
    stub_request(:post, embedding[:endpoint]).to_return(status: 500, body: "private")
    Notebooks::Worker.new.run_once
    expect(file.reload.status).to eq("failed")
    expect(file.error_message).not_to include("private")
    post "#{path}/reindex", headers: user_headers
    expect(response.parsed_body).to include("files" => 1)
    expect(file.reload.status).to eq("pending")
  end

  it "scopes notes, returns null when toggled off and deletes notes" do
    post "#{path}/notebook_notes", params: { name: "My note", data: {} }, headers: user_headers, as: :json
    note = "#{path}/notebook_notes/#{response.parsed_body.fetch('id')}"
    2.times { post "#{note}/toggle_context", headers: user_headers }
    expect(response.parsed_body.fetch("is_context")).to be_nil
    delete note, headers: user_headers
    expect(response.status).to eq(200)
    get "#{path}/notebook_notes", headers: user_headers
    expect(response.parsed_body["records"]).to be_empty
  end

  it "rejects invalid embedding URLs and prevents credential forwarding via redirects" do
    put settings, params: { revision: 0, embedding: embedding.merge(endpoint: "file:///tmp/test") }, headers: user_headers, as: :json
    expect(response.status).to eq(422)
    stub_request(:post, embedding[:endpoint]).to_return(status: 302, headers: { "Location" => "http://other.test/" })
    put settings, params: { revision: 0, embedding: embedding.merge(api_key: "private") }, headers: user_headers, as: :json
    expect(response.status).to eq(502)
    expect(ModelSetting.current.revision).to eq(0)
  end

  it "rejects unsafe project paths and protects against folder wildcard matches" do
    paper = Papers::Project.create(user, "Test")
    file = Rack::Test::UploadedFile.new(StringIO.new("text"), "text/plain", original_filename: "main.tex")
    post "/papers/#{paper.id}/files/upload", params: { file: file, path: "../main.tex" }, headers: user_headers
    expect(response.status).to eq(422)
    paper.paper_files.create!(filename: "main.tex", path: "source/axb/main.tex", storage_key: "private")
    delete "/papers/#{paper.id}/folders", params: { path: "source/a_b" }, headers: user_headers
    expect(response.status).to eq(404)
  end

  it "rejects unsupported notebook files and client model overrides" do
    file = Rack::Test::UploadedFile.new(StringIO.new("x"), "text/html", original_filename: "x.html")
    post "#{path}/notebook_files", params: { name: "x", file: file }, headers: user_headers
    expect(response.status).to eq(422)
    post "#{path}/infer", params: { model_id: "override" }, headers: user_headers, as: :json
    expect(response.status).to eq(422)
  end

  it "paginates notebooks and filters on titles" do
    16.times { |i| Notebook.create!(user: user, title: "Title #{i}") }
    get "/notebooks", headers: user_headers
    expect(response.parsed_body["records"].size).to eq(15)
    get "/notebooks", params: { title: "Title 15" }, headers: user_headers
    expect(response.parsed_body["records"].size).to eq(1)
  end

  it "extracts Word, PowerPoint and Excel text and shared strings" do
    {
      "docx" => ["word/document.xml", "<p><t>Evidence</t></p>"],
      "pptx" => ["ppt/slides/slide1.xml", "<p><t>Evidence</t></p>"],
      "xlsx" => ["xl/worksheets/sheet1.xml", '<row><c t="s"><v>0</v></c></row>']
    }.each do |ext, (entry, xml)|
      bytes = Zip::OutputStream.write_buffer do |zip|
        zip.put_next_entry(entry)
        zip.write(xml)
        zip.put_next_entry("xl/sharedStrings.xml")
        zip.write("<sst><si><t>Evidence</t></si></sst>")
      end.string
      expect(Document.new("sample.#{ext}", bytes).text).to eq("Evidence")
    end
  end

  it "rejects deletion while processing" do
    file = add_file
    file.update!(status: "processing")
    expect(Storage).not_to receive(:delete)
    delete "#{path}/notebook_files/#{file.id}", headers: user_headers
    expect(response.status).to eq(422)
    expect(response.parsed_body).to eq("status" => ["cannot delete"])
  end

  it "reports all invalid paper references before sending a prompt" do
    paper = Papers::Project.create(user, "Paper")
    post "/papers/#{paper.id}/latex_support_inference",
      params: { user_prompt: "help", document_ids: ["missing"], note_ids: ["missing"] },
      headers: user_headers, as: :json
    expect(response.parsed_body).to eq("note_ids" => ["invalid"], "document_ids" => ["invalid"])
  end

  it "supports key rotation without changing the vector identity" do
    configure
    file = add_file
    file.update!(status: "active")
    put settings, params: { revision: 1, embedding: embedding.merge(api_key: "rotated") }, headers: user_headers, as: :json
    expect(response.status).to eq(200)
    expect(file.reload.status).to eq("active")
    expect(ModelSetting.current.embedding_key).to eq("rotated")
    expect(ModelSetting.current.embedding_config_id).to eq(book.embedding_config_id)
    expect(EmbeddingConfig.count).to eq(1)
  end

  it "refuses a malformed prompt and a missing role in a message list" do
    put settings, params: { revision: 0, generation: { endpoint: "http://chat.test/completions", model: "model" } },
      headers: user_headers, as: :json
    post "#{settings}/infer", params: { input: [{ content: "hello" }] }, headers: user_headers, as: :json
    expect(response.status).to eq(422)
    post "#{settings}/infer", params: { prompt: " " }, headers: user_headers, as: :json
    expect(response.status).to eq(422)
  end

  it "uses a browser-reachable hostname when signing downloads" do
    allow(Storage).to receive(:write)
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with("STORAGE_S3_DOWNLOAD_ENDPOINT", anything).and_return("http://browser.test:9900")
    file = Rack::Test::UploadedFile.new(StringIO.new("text"), "text/plain", original_filename: "hello.txt")
    post "/uploads", params: { file: file }
    expect(response.status).to eq(201)
    expect(response.parsed_body.dig("file", "url")).to start_with("http://browser.test:9900/")
  end
end
