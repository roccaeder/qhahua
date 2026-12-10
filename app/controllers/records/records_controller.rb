module Records
  # Pantalla "Registros": todas las importaciones de la empresa, con filtros.
  # La tabla vive en un Turbo Frame: filtrar o pasar de página reemplaza solo
  # la tabla y deja el filtro en la URL.
  class RecordsController < ApplicationController
    include OrganizationContext

    def index
      authorize Record.new, :index?

      @filter = Filter.from_params(params.permit(*Filter::KEYS))
      # Un filtro inválido muestra sus errores y no consulta la base.
      @page = SearchQuery.new.call(@filter, after: params[:after]) if @filter.valid?
      @family_labels = Catalog.family_labels(Current.organization).value
      @countries = Record.origin_countries
    end
  end
end
