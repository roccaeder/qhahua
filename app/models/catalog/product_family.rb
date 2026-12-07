module Catalog
  class ProductFamily < ApplicationRecord
    include NamedRecord

    belongs_to :subcategory
    # La unidad en la que se comparan los precios de la familia.
    belongs_to :unit
    has_many :classification_rules, dependent: :restrict_with_error, inverse_of: :product_family

    unique_name_within :subcategory_id
  end
end
