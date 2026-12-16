module Review
  # La memoria de la revisión: la subcategoría que una persona eligió para una
  # descripción. El worker de Python la aplica antes que las reglas, en cada
  # carga y al reclasificar, así lo decidido a mano nunca se pisa.
  class DescriptionDecision < ApplicationRecord
    include OrganizationScoped

    belongs_to :decided_by, class_name: "User"

    validates :description, :product_family_id, presence: true
  end
end
