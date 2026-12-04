module Catalog
  class Subcategory < ApplicationRecord
    include TaxonomyNode

    belongs_to :category
    has_many :product_families, -> { order(:name) }, dependent: :restrict_with_error, inverse_of: :subcategory

    unique_name_within :category_id
  end
end
