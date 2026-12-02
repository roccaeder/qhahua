# Página de inicio provisional: a dónde llega el usuario tras iniciar sesión.
# La reemplaza la elección de empresa (issue #16).
class HomeController < ApplicationController
  skip_authorization # todavía no hay empresa en contexto

  def show
  end
end
