require "rails_helper"
require "webmock/rspec"

RSpec.describe "TalaLM workspace", type: :request do
  include_context "authentication_context"
  let(:chat) { { endpoint: "http://chat.local/v1/chat/completions", model: "chat", api_key: "secret-chat" } }
  let(:embed) { { endpoint: "http://vectors.local/v1/embeddings", model: "vectors", api_key: "secret-embed" } }
  let(:settings) { "/system/model_settings" }
  let(:files) { {} }

  def call_api(method, path, data = {}, status = 200)
    public_send(method, path, params: data, headers: user_headers, as: (method == :get ? nil : :json))
    expect(response.status).to eq(status), response.body.truncate(500)
    response.parsed_body
  end

  def upload(path, name, content, args = {})
    file = Rack::Test::UploadedFile.new(StringIO.new(content), "text/plain", original_filename: name)
    post path, params: args.merge(file: file), headers: user_headers
    expect(response.status).to eq(201), response.body.truncate(500)
    response.parsed_body
  end

  before do
    stub_request(:post, chat[:endpoint]).with(headers: { "Authorization" => "Bearer secret-chat" })
      .to_return(body: { choices: [{ message: { content: "answer" } }] }.to_json)
    stub_request(:post, embed[:endpoint]).with(headers: { "Authorization" => "Bearer secret-embed" })
      .to_return(body: { data: [{ embedding: [0.1, 0.9] }] }.to_json)
  end

  it "reports health and enforces account access" do
    get "/health"
    expect(response.parsed_body).to eq("status" => "ok")
    get "/dashboard"
    expect(response.status).to eq(401)
    doctor = call_api(:get, "/system/doctor")
    expect(doctor).to have_key("database")
    expect(doctor.dig("app", "name")).to eq("talalmapi")
  end

  it "saves endpoints independently, encrypts keys and detects stale revisions" do
    result = call_api(:put, settings, revision: 0, generation: chat)
    expect(result["configured"]).to be(false)
    expect(result.to_json).not_to include("secret-chat")
    expect(ModelSetting.first.ciphertext_for(:generation_key)).not_to include("secret-chat")
    expect(call_api(:post, "#{settings}/infer", prompt: "hello").dig("response", "choices", 0, "message", "content")).to eq("answer")
    call_api(:post, "#{settings}/embed", { prompt: "hello" }, 503)
    call_api(:put, settings, { revision: 0, embedding: embed }, 409)
    result = call_api(:put, settings, revision: 1, embedding: embed)
    expect(result.dig("embedding", "dimensions")).to eq(2)
    expect(result["configured"]).to be(true)
    expect(call_api(:post, "#{settings}/embed", prompt: "test")["dimensions"]).to eq(2)
    call_api(:put, settings, { revision: 2, generation: chat.except(:api_key).merge(endpoint: "http://new/chat") }, 422)
  end

  it "rejects bad settings, upstream errors, model overrides and malformed vectors" do
    call_api(:put, settings, { revision: 0, embedding: embed.merge(chunk_overlap: 1200) }, 422)
    call_api(:put, settings, revision: 0, generation: chat, embedding: embed)
    call_api(:post, "#{settings}/infer", { prompt: "hi", options: { model: "bad" } }, 422)
    stub_request(:post, chat[:endpoint]).to_timeout
    call_api(:post, "#{settings}/infer", { prompt: "hi" }, 504)
    stub_request(:post, embed[:endpoint]).to_return(body: '{"data":[{"embedding":[1]}]}')
    call_api(:post, "#{settings}/embed", { prompt: "hi" }, 502)
  end

  it "preserves chat roles, options and usage on a keyless custom endpoint" do
    url = "http://127.0.0.1:8080/custom/chat"
    messages = [{ "role" => "developer", "content" => "Be concise." }, { "role" => "user", "content" => "Hi" }]
    call_api(:put, settings, revision: 0, generation: { endpoint: url, model: "local" })
    stub_request(:post, url).with do |request|
      !request.headers.key?("Authorization") && JSON.parse(request.body).slice("model", "messages", "temperature", "max_tokens") ==
        { "model" => "local", "messages" => messages, "temperature" => 0, "max_tokens" => 10 }
    end.to_return(headers: { "Content-Type" => "application/json" }, body: {
      choices: [{ message: { content: "Hi!" }, finish_reason: "stop" }],
      usage: { prompt_tokens: 5, completion_tokens: 2 }
    }.to_json)
    result = call_api(:post, "#{settings}/infer", input: messages, options: { temperature: 0, max_tokens: 10 })
    expect(result["details"]).to include("total_tokens" => 7, "finish_reason" => "stop")
  end

  it "sanitizes malformed responses and provider errors" do
    call_api(:put, settings, revision: 0, generation: chat, embedding: embed)
    stub_request(:post, chat[:endpoint]).to_return(
      { status: 401, body: '{"error":{"message":"secret-chat"}}' },
      { body: 'not json' }, { body: '{"choices":[{"message":{"content":42}}]}' })
    3.times do
      result = call_api(:post, "#{settings}/infer", { prompt: "Hi" }, 502)
      expect(result.to_json).not_to include("secret-chat")
    end
    stub_request(:post, embed[:endpoint]).to_return(body: '{"data":[null]}')
    call_api(:post, "#{settings}/embed", { prompt: "Hi" }, 502)
  end

  context "as a regular user" do
    let(:user_role) { "user" }

    it "cannot edit settings or access another workspace" do
      call_api(:put, settings, { revision: 0, generation: chat }, 403)
      expect(call_api(:get, settings)).not_to have_key("configuration")
      owner = FactoryBot.create(:user)
      book = Notebook.create!(title: "private", user: owner)
      call_api(:get, "/notebooks/#{book.id}", {}, 404)
      call_api(:get, "/papers/#{Paper.create!(user: owner, name: "private").id}", {}, 404)
    end
  end

  context "with storage" do
    before do
      allow(Storage).to receive(:write) { |key, data, type| files[key] = data }
      allow(Storage).to receive(:read) { |key| files.fetch(key) }
      allow(Storage).to receive(:delete) { |key| files.delete(key) }
    end

    it "loads neighboring excerpts together and preserves ranked order without duplicates" do
      call_api(:put, settings, revision: 0, generation: chat, embedding: embed)
      path = "/notebooks/#{call_api(:post, '/notebooks', { title: 'Test' }, 201).fetch('id')}"
      upload("#{path}/notebook_files", "guide.txt", "first", name: "Guide")
      Notebooks::Worker.new.run_once
      first = NotebookVector.sole
      ["second", "third guide", "fourth"].each_with_index do |text, index|
        first.dup.update!(chunk_index: index + 1, text: text)
      end

      reads = []
      track = lambda do |event|
        sql = event.payload[:sql]
        reads << sql if sql.include?('FROM "notebook_vectors"') && sql.partition('WHERE').last.include?('"chunk_index"')
      end
      ActiveSupport::Notifications.subscribed(track, "sql.active_record") do
        call_api(:post, "#{path}/infer", prompt: "Guide third fourth", k: 2)
      end
      expect(reads.size).to eq(1)
      expect(a_request(:post, chat[:endpoint]).with do |req|
        excerpts = JSON.parse(req.body)["messages"].last["content"].split("Question:").first
        excerpts.scan(/first|second|third|fourth/) == %w[second third fourth]
      end).to have_been_made
    end

    it "indexes, retrieves, cites, and reindexes only after confirmation" do
      book = call_api(:post, "/notebooks", { title: "Test" }, 201)
      path = "/notebooks/#{book.fetch('id')}"
      call_api(:put, settings, revision: 0, generation: chat, embedding: embed)
      note = call_api(:post, "#{path}/notebook_notes", { name: "Hint", data: { content: "Context" } }, 201)
      call_api(:post, "#{path}/notebook_notes/#{note['id']}/toggle_context")
      file = upload("#{path}/notebook_files", "source.txt", "This is evidence", name: "Source")
      Notebooks::Worker.new.run_once
      expect(NotebookFile.first.status).to eq("active")
      expect(call_api(:get, "/dashboard").dig("summary", "active_files_count")).to eq(1)
      expect(call_api(:post, "#{path}/infer", prompt: "Evidence?").dig("sources", 0, "id")).to eq(file["id"])
      expect(a_request(:post, chat[:endpoint]).with { |req| req.body.include?("evidence") && req.body.include?("Context") }).to have_been_made
      call_api(:post, "#{path}/infer", prompt: "hi", manual_retrieval: true, document_ids: [file["id"]])
      call_api(:put, settings, revision: 1, generation: chat.merge(model: "next"))
      expect(NotebookFile.first.status).to eq("active")
      change = { revision: 2, embedding: embed.merge(model: "new") }
      expect(call_api(:put, settings, change, 409)).to have_key("impact")
      old_vector = NotebookVector.sole
      updated = call_api(:put, settings, change.merge(confirm_reindex: true))
      expect(NotebookFile.first.status).to eq("pending")
      expect(NotebookVector.sole.id).to eq(old_vector.id)
      call_api(:post, "#{path}/infer", { prompt: "Evidence?" }, 409)
      Notebooks::Worker.new.run_once
      expect(NotebookFile.sole.status).to eq("active")
      expect(NotebookVector.sole.embedding_config_id).to eq(updated["embedding_config_id"])
      expect(NotebookVector.sole.id).not_to eq(old_vector.id)
      expect(call_api(:post, "#{path}/infer", prompt: "Evidence?").dig("sources", 0, "id")).to eq(file["id"])
      call_api(:post, "#{path}/reindex")
      Notebooks::Worker.new.run_once
      expect(NotebookFile.sole.status).to eq("active")
      expect(NotebookVector.count).to eq(1)
      call_api(:delete, path)
      expect(NotebookVector.count).to eq(0)
    end

    it "edits a paper with conflict protection and compiles a real PDF" do
      paper = call_api(:post, "/papers", { name: "Example" }, 201)
      path = "/papers/#{paper.fetch('id')}"
      tex = '\documentclass{article}\begin{document}Hello\end{document}'
      file = upload("#{path}/files/upload", "main.tex", tex)
      expect(file["path"]).to eq("source/main.tex")
      url = "#{path}/files/#{file['id']}/content"
      expect(call_api(:get, url)["content"]).to eq(tex)
      call_api(:put, url, content: tex, last_known_updated_at: file["updated_at"])
      call_api(:put, url, { content: "", last_known_updated_at: "stale" }, 409)
      job = call_api(:post, "#{path}/compile", {}, 201)
      expect(job["status"]).to eq("pending")
      Papers::Compile.run_once
      job = call_api(:get, "#{path}/compile-jobs/#{job.fetch('id')}")
      expect(job["status"]).to eq("success"), job["logs"]
      get "#{path}/latest-pdf", headers: user_headers
      expect(response.body).to start_with("%PDF")
      expect(Document.new("output.pdf", response.body).text).to include("Hello")
      call_api(:put, settings, revision: 0, generation: chat)
      expect(call_api(:post, "#{path}/latex_support_inference", user_prompt: "help", document_ids: [file["id"]])["content"]).to eq("answer")
      call_api(:delete, path)
      expect(files).to be_empty
    end
  end
end
