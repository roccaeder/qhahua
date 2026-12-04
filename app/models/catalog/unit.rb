module Catalog
  class Unit < ApplicationRecord
    include NamedRecord

    SYMBOL_MAX_LENGTH = 10

    has_many :product_families, dependent: :restrict_with_error, inverse_of: :unit

    normalizes :symbol, with: ->(symbol) { symbol.squish }

    unique_name_within :organization_id
    validates :symbol, presence: true, length: { maximum: SYMBOL_MAX_LENGTH },
      uniqueness: { scope: :organization_id, case_sensitive: false }
  end
end
