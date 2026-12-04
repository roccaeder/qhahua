module Catalog
  class CategoriesController < ResourcesController
    private
      def model = Category
      def preloads = :subcategories
  end
end
