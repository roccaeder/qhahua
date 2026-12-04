module Catalog
  # Lo común a los tres niveles de la taxonomía: pertenecen a una empresa y
  # tienen un nombre que no se repite dentro de su padre.
  module TaxonomyNode
    extend ActiveSupport::Concern

    NAME_MAX_LENGTH = 80

    included do
      include OrganizationScoped

      normalizes :name, with: ->(name) { name.squish }

      validates :name, presence: true, length: { maximum: NAME_MAX_LENGTH }
    end

    class_methods do
      # El nombre es único entre hermanos, sin distinguir mayúsculas.
      def unique_name_within(parent_key)
        validates :name, uniqueness: { scope: parent_key, case_sensitive: false }
      end
    end
  end
end
