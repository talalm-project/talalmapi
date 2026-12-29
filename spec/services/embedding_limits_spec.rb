require "rails_helper"
require "webmock/rspec"

RSpec.describe "Embedding input limits" do
  let(:endpoint) { "http://127.0.0.1:8081/v1/embeddings" }
  let(:config) { { "model" => "local", "endpoint" => endpoint, "chunk_size" => 1200, "chunk_overlap" => 120 } }
  let(:settings) { double(embedding: config, embedding_key: nil, embedding_config: double(dimensions: 2)) }
  let(:overflow) do
    { status: 400, body: { error: { type: "invalid_request_error",
      message: "input (602 tokens) is too large to process. increase the physical batch size (current batch size: 512)" } }.to_json }
  end
  let(:success) { { body: { data: [{ index: 0, embedding: [0.1, 0.9] }] }.to_json } }

  it "retries oversized chunks without skipping text or colliding indices" do
    stub_request(:post, endpoint).to_return { |req| JSON.parse(req.body)["input"].length > 600 ? overflow : success }
    records = Document.new("sample.txt", "a" * 1200 + "end").records(settings)
    expect(records.pluck(:chunk_index)).to eq([0, 1, 2])
    expect(records.map { |r| r[:metadata][:offset] }).to eq([0, 480, 960])
    expect(records.last[:text]).to end_with("end")
  end

  it "retries the current question when history exceeds the encoder window" do
    stub_request(:post, endpoint).to_return(overflow, success)
    expect(Embeddings.for(settings).query("long history\nquestion", "question")).to eq([0.1, 0.9])
    expect(a_request(:post, endpoint).with(body: { model: "local", input: "question" })).to have_been_made.once
  end

  it "reports an oversized standalone question once without exposing upstream data" do
    stub_request(:post, endpoint).to_return(overflow)
    expect { Embeddings.for(settings).vector("question") }.to raise_error(ApiError) { |e| expect(e.status).to eq(422) }
    expect(a_request(:post, endpoint)).to have_been_made.once
  end

  it "caps overlap when a reduction would otherwise stall indexing" do
    config.merge!("chunk_size" => 8, "chunk_overlap" => 7)
    stub_request(:post, endpoint).to_return({ status: 413 }, success)
    records = Document.new("a.txt", "abcdefghij").records(settings)
    expect(records.pluck(:text)).to eq(%w[abcd cdef efgh ghij])
  end

  it "bounds retries when even smaller inputs are rejected" do
    stub_request(:post, endpoint).to_return(overflow)
    expect { Document.new("a.txt", "a" * 1200).records(settings) }.to raise_error(Embeddings::InputTooLong)
    expect(a_request(:post, endpoint)).to have_been_made.times(9)
  end

  it "never splits on unrelated provider errors" do
    stub_request(:post, endpoint).to_return(status: 400, body: '{"error":{"message":"invalid model"}}')
    expect { Document.new("a.txt", "abc").records(settings) }.to raise_error(ApiError) { |e| expect(e.status).to eq(502) }
    expect(a_request(:post, endpoint)).to have_been_made.once
  end
end
