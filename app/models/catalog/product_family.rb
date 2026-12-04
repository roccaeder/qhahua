module Catalog
  class ProductFamily < ApplicationRecord
    include NamedRecord

    belongs_to :subcategory
    # La unidad en la que se comparan los precios de la familia.
    belongs_to :unit

    unique_name_within :subcategory_id
  end
end
