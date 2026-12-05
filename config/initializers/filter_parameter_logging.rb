# Be sure to restart your server when you modify this file.

# Configure parameters to be partially matched (e.g. passw matches password) and filtered from the log file.
# Use this to limit dissemination of sensitive information.
# See the ActiveSupport::ParameterFilter documentation for supported notations and behaviors.
Rails.application.config.filter_parameters += [
  :passw, :email, :api_key, :credential, :secret, :token, :_key, :crypt, :salt, :certificate, :otp, :ssn, :cvv, :cvc
]

# User script reports name the member's tracker account. Kept out of the log like their tracker key; the
# exact match on user_id leaves ids such as invited_by_user_id readable.
Rails.application.config.filter_parameters += [ :username, /\Auser_id\z/ ]
