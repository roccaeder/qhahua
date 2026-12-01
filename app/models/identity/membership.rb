module Identity
  # Une a una persona con una empresa y guarda su rol allí.
  # Qué puede hacer cada rol lo decide #17; aquí solo se guarda.
  class Membership < ApplicationRecord
    belongs_to :user
    belongs_to :organization, class_name: "Identity::Organization"

    enum :role, { owner: "owner", admin: "admin", analyst: "analyst", viewer: "viewer" }, validate: true

    validates :user_id, uniqueness: { scope: :organization_id }
  end
end
