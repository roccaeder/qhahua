module Review
  # El historial de la revisión: quién asignó qué grupo a qué subcategoría,
  # cuándo, y a cuántas descripciones y filas alcanzó en ese momento. Una
  # decisión deshecha se queda en el historial con quién la deshizo y cuándo.
  class ReviewDecision < ApplicationRecord
    include OrganizationScoped

    belongs_to :user
    belongs_to :reverted_by, class_name: "User", optional: true

    scope :recent, ->(limit) { includes(:user, :reverted_by).order(created_at: :desc, id: :desc).limit(limit) }

    def reverted? = reverted_at.present?

    # "No clasificar": la persona decidió dejar el grupo sin subcategoría.
    def dismissed? = product_family_id.nil?

    validates :description_group, presence: true
    validates :descriptions_count, :rows_count, numericality: { only_integer: true, greater_than: 0 }
  end
end
