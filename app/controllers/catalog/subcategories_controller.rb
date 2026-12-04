module Catalog
  class SubcategoriesController < NodesController
    private
      def model = Subcategory
      def node_params = params.expect(subcategory: [ :name ])

      # El padre solo se elige al crear: no se puede mover un nivel a otro.
      def build_node
        Category.find(params[:category_id]).subcategories.build(node_params)
      end
  end
end
