module Catalog
  # Crear, renombrar y borrar es igual en los tres niveles. Cada subclase dice
  # qué modelo maneja, qué atributos acepta y cómo arma un registro nuevo.
  class NodesController < ApplicationController
    include OrganizationContext

    before_action :set_node, only: %i[ update destroy ]

    def create
      node = authorize build_node, :create?

      redirect_after node.save, node, notice: t("catalog.nodes.created")
    end

    def update
      authorize @node, :update?

      redirect_after @node.update(node_params), @node, notice: t("catalog.nodes.updated")
    end

    def destroy
      authorize @node, :destroy?

      redirect_after @node.destroy, @node, notice: t("catalog.nodes.destroyed")
    end

    private
      def model = raise(NotImplementedError)
      def node_params = raise(NotImplementedError)
      def build_node = model.new(node_params)

      # El modelo está limitado a la empresa actual: lo de otra responde 404.
      def set_node
        @node = model.find(params[:id])
      end

      def redirect_after(saved, node, notice:)
        flash_message = saved ? { notice: notice } : { alert: node.errors.full_messages.to_sentence }
        redirect_to catalog_path(Current.organization), status: :see_other, **flash_message
      end
  end
end
