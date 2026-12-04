module Catalog
  class CategoriesController < NodesController
    private
      def model = Category
      def node_params = params.expect(category: [ :name ])
  end
end
