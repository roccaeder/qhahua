module Catalog
  class ClassificationRulesController < ResourcesController
    private
      def model = ClassificationRule
      def permitted_attributes = [ :name, :product_family_id ]
      def preloads = { product_family: { subcategory: :category } }
      def filter_key = :product_family_id
  end
end
