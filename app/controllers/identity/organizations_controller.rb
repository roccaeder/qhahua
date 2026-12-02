module Identity
  # Pantalla mínima para comprobar el acceso por empresa; la reemplaza #16.
  class OrganizationsController < ApplicationController
    include OrganizationContext

    def show
      authorize Current.organization, :show?
    end
  end
end
