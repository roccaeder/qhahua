class User < ApplicationRecord
  INVITATION_EXPIRES_IN = 7.days

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :memberships, class_name: "Identity::Membership", dependent: :destroy
  has_many :organizations, through: :memberships, class_name: "Identity::Organization"

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  # Deja de servir al definir la contraseña, porque cambia el salt.
  generates_token_for :invitation, expires_in: INVITATION_EXPIRES_IN do
    password_salt&.last(10)
  end
end
