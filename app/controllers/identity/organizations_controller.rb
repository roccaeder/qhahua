module Identity
  # Inicio de cada empresa. Mínimo por ahora: las pantallas de negocio llegan después.
  class OrganizationsController < ApplicationController
    include OrganizationContext

    def show
      authorize Current.organization, :show?
    end
  end
end
