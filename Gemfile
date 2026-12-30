source "https://rubygems.org"

gem "rails"
gem "pg"
gem "puma"
gem "bcrypt"
gem "tzinfo-data", platforms: %i[ windows jruby ]
gem "bootsnap", require: false
gem "kamal", require: false
gem "json"
gem "jwt"
gem "thruster", require: false
gem "rack-cors"
gem "dotenv-rails"
gem "kaminari"

group :test do
  gem "rspec-rails"
end

group :development, :test do
  gem "factory_bot_rails"
  gem "faker"
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"
  gem "brakeman", require: false
end

gem "ruby_llm", "~> 2.3.0"
gem "aws-sdk-s3", require: "aws-sdk-s3"
gem "neighbor"
gem "rubyzip", require: "zip"
gem "pdf-reader", require: "pdf/reader"
gem "webmock", group: :test, require: false
