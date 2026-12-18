module Review
  # La memoria de la revisión: la subcategoría que una persona eligió para una
  # descripción. El worker de Python la aplica antes que las reglas, en cada
  # carga y al reclasificar, así lo decidido a mano nunca se pisa.
  class DescriptionDecision < ApplicationRecord
    include OrganizationScoped

    belongs_to :decided_by, class_name: "User"
    # La decisión que la guardó: deshacerla borra estas descripciones.
    belongs_to :review_decision, optional: true

    # Sin subcategoría es "no clasificar": el worker la deja sin subcategoría y sin grupo.
    validates :description, presence: true
  end
end
