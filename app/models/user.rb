class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :memberships, class_name: "Identity::Membership", dependent: :destroy
  has_many :organizations, through: :memberships, class_name: "Identity::Organization"

  normalizes :email_address, with: ->(e) { e.strip.downcase }
end
