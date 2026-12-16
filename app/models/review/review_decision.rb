module Review
  # El historial de la revisión: quién asignó qué grupo a qué subcategoría,
  # cuándo, y a cuántas descripciones y filas alcanzó en ese momento.
  class ReviewDecision < ApplicationRecord
    include OrganizationScoped

    belongs_to :user

    scope :recent, ->(limit) { includes(:user).order(created_at: :desc, id: :desc).limit(limit) }

    validates :description_group, :product_family_id, presence: true
    validates :descriptions_count, :rows_count, numericality: { only_integer: true, greater_than: 0 }
  end
end
