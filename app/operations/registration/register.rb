module Registration
  class Register < Users::Save
    def initialize(first_name:, last_name:, email:, password:, password_confirmation:)
      super(
        first_name: first_name.is_a?(String) ? first_name.strip : nil,
        last_name: last_name.is_a?(String) ? last_name.strip : nil,
        email: email.is_a?(String) ? email.strip.downcase : nil,
        password: password.is_a?(String) ? password : nil,
        password_confirmation: password_confirmation.is_a?(String) ? password_confirmation : nil
      )
      @payload.delete(:role)
    end

    def execute!
      super
    rescue ActiveRecord::RecordNotUnique
      @payload[:email] << "already taken"
      count_errors!
    end

    private

    def validate!
      if @password.present?
        @payload[:password] << "must be at least 8 characters" if @password.length < 8
        @payload[:password] << "must be at most 72 bytes" if @password.bytesize > 72
      end
      super
    end

    def email_taken?
      User.exists?(["LOWER(TRIM(email)) = ?", @email])
    end
  end
end
