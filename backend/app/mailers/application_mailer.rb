# メールの土台。送り元は .env の GMAIL_ADDRESS（NF-18、D-7 3-2）
class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("GMAIL_ADDRESS", "household-finances@example.com") }
  layout "mailer"
end
