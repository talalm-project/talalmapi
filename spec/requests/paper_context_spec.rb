require "rails_helper"
require "webmock/rspec"

RSpec.describe "Paper assistant notebook references", type: :request do
  include_context "authentication_context"

  it "passes the selected note text without the stored chat response or signed source URLs" do
    endpoint = "http://chat.test/v1/chat/completions"
    put "/system/model_settings", params: { revision: 0, generation: { endpoint: endpoint, model: "chat" } },
      headers: user_headers, as: :json
    book = Notebooks::Save.new(user, "title" => "References").execute!
    paper = Papers::Project.create(user, "Paper")
    note = book.notebook_notes.create!(name: "Outline", data: {
      content: "Use two sections", response: { sources: [{ url: "https://storage.test/signed-source" }] }
    })
    stub_request(:post, endpoint).to_return(body: { choices: [{ message: { content: "answer" } }] }.to_json)
    post "/papers/#{paper.id}/latex_support_inference", params: { user_prompt: "Help",
      notebook_id: book.id, notebook_note_ids: [note.id], notebook_file_ids: [] }, headers: user_headers, as: :json
    expect(response.status).to eq(200)
    expect(a_request(:post, endpoint).with { |req| req.body.include?("Use two sections") && !req.body.include?("signed-source") }).to have_been_made
  end
end
