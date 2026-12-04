module Catalog
  class UnitsController < ResourcesController
    private
      def model = Unit
      def permitted_attributes = [ :name, :symbol ]
      def preloads = :product_families
  end
end
