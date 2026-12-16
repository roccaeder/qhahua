# Fachada del módulo Exports: la única puerta de entrada para el resto de la app.
#
# La fachada crece solo cuando otro módulo necesita algo nuevo.
module Exports
  module_function

  # Pide el Excel de la lista de registros con el mismo filtro de la pantalla.
  # El worker de Python lo arma en segundo plano.
  #
  #   Exports.request(organization: org, user: Current.user, filter: Records::Filter.from_params(params))
  #   # => Result.ok(export_request)
  #   # => Result.failure(:invalid_filter, messages: […])
  def request(organization:, user:, filter:)
    Current.set(organization: organization) { RequestExport.new.call(user: user, filter: filter) }
  end
end
