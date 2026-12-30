require "rails_helper"

RSpec.describe "POST /register", type: :request do
  include ApiHelpers

  let(:attributes) do
    { first_name: " Ada ", last_name: " Lovelace ", email: " Ada@Example.com ",
      password: "pass1234", password_confirmation: "pass1234" }
  end

  def register(input)
    post "/register", params: input, as: :json
  end

  def expect_invalid(input, *fields)
    expect { register(input) }.not_to change(User, :count)
    expect(response).to have_http_status(:unprocessable_content)
    fields.each { |field| expect(response.parsed_body.fetch(field.to_s)).to include(a_kind_of(String)) }
    expect(response.parsed_body).not_to have_key("token")
  end

  it "creates an active regular user, returns a session and permits subsequent login" do
    expect { register(attributes.merge(role: "admin", status: "pending")) }.to change(User, :count).by(1)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.keys).to eq(["token"])
    user = User.find_by!(email: "ada@example.com")
    expect(user).to have_attributes(first_name: "Ada", last_name: "Lovelace", role: "user", status: "active")
    expect(password_match?(attributes[:password], user.encrypted_password)).to be(true)
    expect(decode_jwt(response.parsed_body["token"]).first).to include("id" => user.id, "role" => "user")

    post "/login", params: attributes.slice(:email, :password), as: :json
    expect(response).to have_http_status(:ok)
  end

  it "reserves mixed-case addresses and keeps existing accounts accessible" do
    existing = FactoryBot.create(:user, email: "Ada@Example.com")
    expect_invalid(attributes, :email)
    post "/login", params: { email: existing.email, password: "password" }, as: :json
    expect(response).to have_http_status(:ok)
  end

  it "reports concurrent registrations as an email error" do
    allow(User).to receive(:new).and_wrap_original do |build, *args|
      build.call(*args).tap do |user|
        allow(user).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique)
      end
    end
    expect_invalid(attributes, :email)
    expect(response.parsed_body["email"]).to eq(["already taken"])
  end

  it "requires all five strings" do
    expect_invalid({}, *attributes.keys)
    expect_invalid(attributes.transform_values { "  " }, *attributes.keys)
    expect_invalid(attributes.transform_values { ["bad"] }, *attributes.keys)
  end

  it "validates email and confirmation" do
    expect_invalid(attributes.merge(email: "bad", password_confirmation: "different"),
      :email, :password, :password_confirmation)
  end

  it "enforces character and byte boundaries before hashing" do
    ["1234567", "é" * 37].each do |password|
      expect_invalid(attributes.merge(password: password, password_confirmation: password), :password)
    end
    register(attributes.merge(password: "é" * 36, password_confirmation: "é" * 36))
    expect(response).to have_http_status(:ok)
  end
end
