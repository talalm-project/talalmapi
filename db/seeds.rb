if ENV["ADMIN_PASSWORD"].present? || !Rails.env.production?
  User.find_or_create_by!(email: ENV.fetch("ADMIN_EMAIL", "admin@example.com")) do |user|
    user.first_name = "Admin"
    user.last_name = "User"
    user.role = "admin"
    user.status = "active"
    user.encrypted_password = BCrypt::Password.create(ENV.fetch("ADMIN_PASSWORD", "password").presence || "password")
  end
end
