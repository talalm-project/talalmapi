require "rails_helper"
require "webmock/rspec"

RSpec.describe "Notebook recovery", type: :request do
  include_context "authentication_context"
  let(:book) { Notebooks::Save.new(user, "title" => "Notes").execute! }
  let(:path) { "/notebooks/#{book.id}" }
  let(:chat) { "http://chat.test/v1/chat/completions" }
  let(:messages) { [{ role: "user", content: "What is my reference?" }] }

  before do
    put "/system/model_settings", params: { revision: 0, generation: { endpoint: chat, model: "chat" } },
      headers: user_headers, as: :json
    expect(response.status).to eq(200)
    stub_request(:post, chat).to_return(body: { choices: [{ message: { content: "A" } }] }.to_json)
  end

  it "answers from context notes with only inference configured" do
    book.notebook_notes.create!(name: "Reference", data: { content: "Source A" }, is_context: true)
    post "#{path}/infer", params: { input: messages, k: 5 }, headers: user_headers, as: :json
    expect(response.status).to eq(200)
    expect(response.parsed_body["sources"]).to eq([])
    expect(a_request(:post, chat).with { |r| r.body.include?("Source A") }).to have_been_made
  end

  it "does not silently omit files when automatic retrieval lacks an endpoint" do
    file = book.notebook_files.create!(name: "A", filename: "a.txt", object_key: "a")
    post "#{path}/infer", params: { input: messages }, headers: user_headers, as: :json
    expect(response.status).to eq(503)
    expect(a_request(:post, chat)).not_to have_been_made
    allow(Storage).to receive(:read).with("a").and_return("Reference A")
    post "#{path}/infer", params: { input: messages, manual_retrieval: true, document_ids: [file.id] },
      headers: user_headers, as: :json
    expect(response.parsed_body.dig("sources", 0, "id")).to eq(file.id)
  end

  it "lets the owner remove failed uploads and resume automatic retrieval" do
    file = book.notebook_files.create!(name: "Bad", filename: "bad.txt", object_key: "broken", status: "failed")
    expect(Storage).to receive(:delete).with("broken")
    delete "#{path}/notebook_files/#{file.id}", headers: user_headers
    expect(response.status).to eq(200)
    expect(book.notebook_files.reload).to be_empty
    post "#{path}/infer", params: { input: messages }, headers: user_headers, as: :json
    expect(response.status).to eq(200)
  end

  it "rejects empty provider responses before the frontend can append an invalid history entry" do
    stub_request(:post, chat).to_return(body: { choices: [{ message: { content: " " } }] }.to_json)
    post "/system/model_settings/infer", params: { input: messages }, headers: user_headers, as: :json
    expect(response.status).to eq(502)
  end
end
