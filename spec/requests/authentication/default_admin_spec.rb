require "rails_helper"
require "rake"

RSpec.describe "users:create_default_admin", type: :request do
  before(:all) do
    Rails.application.load_tasks unless Rake::Task.task_defined?("users:create_default_admin")
  end

  let(:task) { Rake::Task["users:create_default_admin"] }
  let(:email) { "admin@example.com" }

  it "creates an active administrator who can sign in" do
    expect { task.execute }.to change(User, :count).by(1)
    expect(User.find_by!(email: email)).to have_attributes(
      first_name: "admin", last_name: "example", role: "admin", status: "active"
    )

    post "/login", params: { email: email, password: "password" }
    expect(response).to have_http_status(:ok)
  end

  it "refuses to create the default account in production" do
    allow(Rails.env).to receive(:production?).and_return(true)

    expect { task.execute }.to raise_error(SystemExit, /users:create_admin/)
    expect(User.exists?(email: email)).to be(false)
  end

  it "leaves an existing account unchanged" do
    user = FactoryBot.create(:user, email: email)

    expect { task.execute }.not_to change { user.reload.attributes }
  end
end
