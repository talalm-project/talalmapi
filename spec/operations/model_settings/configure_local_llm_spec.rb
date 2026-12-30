require "rails_helper"
require "webmock/rspec"

RSpec.describe "Local model setup" do
  let(:admin) { FactoryBot.create(:user, :admin) }
  let(:endpoint) { "http://127.0.0.1:8081/v1/embeddings" }
  let(:env) { {} }

  def configure
    ModelSettings::ConfigureLocalLlm.new(admin, env: env).execute!
  end

  it "probes the local encoder without authentication and leaves configured models alone on rerun" do
    probe = stub_request(:post, endpoint).with do |request|
      !request.headers.key?("Authorization") &&
        JSON.parse(request.body) == { "model" => "models/bge-small-f16.gguf", "input" => "dimension check" }
    end.to_return(body: '{"data":[{"embedding":[0.1,0.2]}]}')
    2.times { configure }
    settings = ModelSetting.current
    expect(settings.revision).to eq(1)
    expect(settings.generation).to include("endpoint" => "http://127.0.0.1:8080/v1/chat/completions",
      "model" => "models/Qwen3-Coder-30B-A3B-Instruct-Q4_K_M.gguf")
    expect(settings.embedding_config.dimensions).to eq(2)
    expect(probe).to have_been_requested.once
  end

  it "fills just the missing section using overrides and keeps the other key isolated" do
    ModelSettings::Save.new(admin, "revision" => 0, "generation" => {
      "endpoint" => "https://example.org/chat", "api_key" => "private", "model" => "original"
    }).execute!
    env.merge!("LLM_EMBEDDING_ENDPOINT" => "http://localhost:8900/custom", "LLM_EMBEDDING_MODEL" => "custom")
    stub_request(:post, env["LLM_EMBEDDING_ENDPOINT"]).with do |request|
      !request.headers.key?("Authorization") && JSON.parse(request.body)["model"] == "custom"
    end.to_return(body: '{"data":[{"embedding":[0.1]}]}')
    configure
    expect(ModelSetting.current.generation_key).to eq("private")
    expect(ModelSetting.current.generation["model"]).to eq("original")
    expect(ModelSetting.current.embedding["model"]).to eq("custom")
  end

  it "leaves both sections untouched on probe failure" do
    stub_request(:post, endpoint).to_timeout
    expect { configure }.to raise_error(ApiError) { |error| expect(error.status).to eq(504) }
    expect(ModelSetting.current.revision).to eq(0)
  end
end
