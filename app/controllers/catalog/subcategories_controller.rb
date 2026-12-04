module Catalog
  class SubcategoriesController < ResourcesController
    private
      def model = Subcategory
      def permitted_attributes = [ :name, :category_id ]
      def preloads = [ :category, :product_families ]
      def filter_key = :category_id
  end
end
