module Catalog
  # Listar, crear, editar y quitar es igual en todas las tablas del catálogo.
  # Cada subclase dice qué modelo maneja y qué atributos acepta; sus columnas y
  # campos están en los parciales de su carpeta de vistas.
  class ResourcesController < ApplicationController
    include OrganizationContext

    before_action :set_record, only: %i[ edit update destroy ]
    helper_method :model, :filter_key

    def index
      authorize model, :index?
      @page = ListQuery.new(model.preload(preloads)).call(search: params[:q], filters: filters, after: params[:after])
    end

    def new
      @record = authorize model.new, :create?
    end

    def create
      @record = authorize model.new(record_params), :create?

      save_or_show_errors(@record.save, :new, notice: t("catalog.records.created"))
    end

    def edit
      authorize @record, :update?
    end

    def update
      authorize @record, :update?

      save_or_show_errors(@record.update(record_params), :edit, notice: t("catalog.records.updated"))
    end

    def destroy
      authorize @record, :destroy?

      removed = destroy_record
      flash_message = removed ? { notice: t("catalog.records.destroyed") } : { alert: @record.errors.full_messages.to_sentence }
      redirect_to index_path, status: :see_other, **flash_message
    end

    private
      def model = raise(NotImplementedError)
      def permitted_attributes = [ :name ]
      def preloads = []
      # Atributo del padre por el que se puede filtrar la tabla, si lo hay.
      def filter_key = nil

      # Las filas cargadas (Ingestion) apuntan al catálogo con una clave foránea:
      # el catálogo no las conoce, así que la base es la que impide el borrado.
      def destroy_record
        @record.destroy
      rescue ActiveRecord::InvalidForeignKey
        @record.errors.add(:base, t("catalog.records.in_use"))
        false
      end

      def filters
        filter_key ? { filter_key => params[filter_key] } : {}
      end

      def record_params
        params.expect(model.model_name.element.to_sym => permitted_attributes)
      end

      # El modelo está limitado a la empresa actual: lo de otra responde 404.
      def set_record
        @record = model.find(params[:id])
      end

      # Si falla se vuelve al formulario, sin perder lo escrito.
      def save_or_show_errors(saved, form, notice:)
        return redirect_to(index_path, status: :see_other, notice: notice) if saved

        render form, status: :unprocessable_entity
      end

      def index_path
        url_for(action: :index, slug: Current.organization.slug, only_path: true)
      end
  end
end
