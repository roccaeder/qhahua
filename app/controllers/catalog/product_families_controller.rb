module Catalog
  class ProductFamiliesController < ResourcesController
    private
      def model = ProductFamily
      def permitted_attributes = [ :name, :subcategory_id, :unit_id ]
      def preloads = [ :unit, { subcategory: :category } ]
      def filter_key = :subcategory_id
  end
end
