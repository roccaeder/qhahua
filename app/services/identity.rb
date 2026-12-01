# Fachada del módulo Identity: la única puerta de entrada para el resto de la app.
#
# Otros módulos y los controladores usan estos métodos, nunca User ni Session
# directamente (CLAUDE.md §2). Todos devuelven un Result.
#
# La fachada crece solo cuando otro módulo necesita algo nuevo.
module Identity
  module_function

  # Comprueba correo y contraseña.
  # Compara la contraseña en tiempo constante (User.authenticate_by), y el correo
  # se normaliza (minúsculas, sin espacios) antes de buscar.
  #
  #   Identity.authenticate(email_address: "ana@acme.com", password: "…")
  #   # => Result.ok(user) o Result.failure(:invalid_credentials)
  def authenticate(email_address:, password:)
    user = User.authenticate_by(email_address: email_address, password: password)
    return Result.failure(:invalid_credentials) unless user

    Result.ok(user)
  end

  # Abre una sesión en la base de datos. Las cookies las maneja el controlador.
  #
  #   Identity.start_session(user: user, user_agent: request.user_agent, ip_address: request.remote_ip)
  #   # => Result.ok(session)
  def start_session(user:, user_agent:, ip_address:)
    Result.ok(user.sessions.create!(user_agent: user_agent, ip_address: ip_address))
  end

  # Cierra una sesión. Cerrar una sesión que ya no existe no es un error.
  #
  #   Identity.end_session(Current.session)  # => Result.ok
  def end_session(session)
    session&.destroy!
    Result.ok
  end
end
