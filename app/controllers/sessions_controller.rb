class SessionsController < ApplicationController
  layout "auth"
  allow_unauthenticated_access only: %i[ new create ]
  skip_authorization
  rate_limit to: 10, within: 3.minutes, only: :create,
    with: -> { redirect_to new_session_path, alert: t("sessions.rate_limited") }

  def new
  end

  def create
    # permit solo deja pasar valores simples (descarta arrays u objetos enviados a propósito).
    credentials = params.permit(:email_address, :password)
    result = Identity.authenticate(email_address: credentials[:email_address], password: credentials[:password])

    if result.success?
      start_new_session_for result.value
      redirect_to after_authentication_url
    else
      # Mismo mensaje si falla el correo o la contraseña: no revela qué dato existe.
      redirect_to new_session_path, alert: t("sessions.invalid_credentials")
    end
  end

  def destroy
    terminate_session
    redirect_to new_session_path, status: :see_other
  end
end
