module Catalog
  class Category < ApplicationRecord
    include TaxonomyNode

    has_many :subcategories, -> { order(:name) }, dependent: :restrict_with_error, inverse_of: :category

    unique_name_within :organization_id
  end
end
