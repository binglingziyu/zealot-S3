# frozen_string_literal: true

Rails.application.config.filter_parameters += %i[
  passw email secret token _key crypt salt certificate otp ssn cvv cvc
  license gem bundle gateway dsn
]

Rails.application.config.filter_parameters += %i[
  credentials credentials_ciphertext secret_access_key access_key_id session_token
  multipart_upload_id signature signed_url ticket
]
