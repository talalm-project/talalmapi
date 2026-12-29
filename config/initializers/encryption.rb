# Use the same stable SECRET_KEY_BASE in the API and the worker.
%w[primary_key deterministic_key key_derivation_salt].each do |purpose|
  Rails.application.config.active_record.encryption.public_send(
    "#{purpose}=", Rails.application.key_generator.generate_key("talalmapi.#{purpose}", 32).unpack1("H*")
  )
end
