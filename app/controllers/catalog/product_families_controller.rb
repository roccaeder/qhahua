module Catalog
  class ProductFamiliesController < NodesController
    private
      def model = ProductFamily
      def node_params = params.expect(product_family: [ :name, :comparable_unit ])

      def build_node
        Subcategory.find(params[:subcategory_id]).product_families.build(node_params)
      end
  end
end
