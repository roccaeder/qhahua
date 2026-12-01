class PasswordsMailer < ApplicationMailer
  # El asunto sale de es.passwords_mailer.reset.subject.
  def reset(user)
    @user = user
    mail to: user.email_address
  end
end
