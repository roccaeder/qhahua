module Catalog
  # Lo común a los registros del catálogo: pertenecen a una empresa y tienen un
  # nombre que no se repite dentro de su grupo.
  module NamedRecord
    extend ActiveSupport::Concern

    NAME_MAX_LENGTH = 80

    included do
      include OrganizationScoped

      normalizes :name, with: ->(name) { name.squish }

      validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }
    end

    class_methods do
      # El nombre es único dentro del grupo, sin distinguir mayúsculas.
      def unique_name_within(group_key)
        validates :name, uniqueness: { scope: group_key, case_sensitive: false }
      end
    end
  end
end
