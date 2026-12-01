# Se incluye en todo modelo de negocio (tabla con organization_id).
#
#   class ImportBatch < ApplicationRecord
#     include OrganizationScoped
#   end
#
# Toda consulta queda limitada a Current.organization y todo registro nuevo
# toma esa empresa. Sin empresa en contexto se lanza MissingOrganizationContext
# en vez de devolver datos de todas las empresas.
#
# Jobs y tareas de mantenimiento fijan la empresa de forma explícita:
#
#   Current.set(organization: organization) { ImportBatch.count }
module OrganizationScoped
  extend ActiveSupport::Concern

  class MissingOrganizationContext < StandardError
    def initialize(model_name)
      super("#{model_name} se consultó sin Current.organization. Fija la empresa con Current.set(organization: …).")
    end
  end

  included do
    belongs_to :organization, class_name: "Identity::Organization"

    # El where también asigna organization_id a los registros nuevos.
    default_scope do
      organization = Current.organization
      raise MissingOrganizationContext, name unless organization

      where(organization_id: organization.id)
    end
  end
end
