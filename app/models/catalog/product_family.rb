module Catalog
  class ProductFamily < ApplicationRecord
    include TaxonomyNode

    # Lista cerrada: comparar precios exige que la unidad se escriba siempre igual.
    COMPARABLE_UNITS = %w[unit liter kilogram].freeze

    belongs_to :subcategory

    enum :comparable_unit, COMPARABLE_UNITS.index_by(&:itself), prefix: :priced_per, validate: true

    unique_name_within :subcategory_id
  end
end
