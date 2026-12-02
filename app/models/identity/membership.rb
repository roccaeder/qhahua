module Identity
  # Une a una persona con una empresa y guarda su rol allí.
  # Qué puede hacer cada rol lo decide #17; aquí solo se guarda.
  class Membership < ApplicationRecord
    # De menor a mayor poder: cada rol puede lo que puede el anterior.
    ROLE_HIERARCHY = %w[viewer analyst admin owner].freeze

    belongs_to :user
    belongs_to :organization, class_name: "Identity::Organization"

    enum :role, { owner: "owner", admin: "admin", analyst: "analyst", viewer: "viewer" }, validate: true

    scope :by_organization_name, -> { includes(:organization).references(:organization).order("organizations.name") }

    validates :user_id, uniqueness: { scope: :organization_id }

    def at_least?(minimum_role)
      ROLE_HIERARCHY.index(role) >= ROLE_HIERARCHY.index(minimum_role.to_s)
    end
  end
end
