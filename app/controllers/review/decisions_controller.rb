module Review
  # Asigna un grupo a una subcategoría (existente o nueva) y vuelve a la lista.
  class DecisionsController < ApplicationController
    include OrganizationContext

    before_action { authorize ReviewDecision.new, :create? }

    def create
      respond_with Review.decide(organization: Current.organization, user: Current.user,
        group: params.require(:group), family_id: params[:family_id], out_of_market: out_of_market?)
    end

    # El grupo es un producto que el catálogo no tiene: se crea la subcategoría.
    def create_with_new_family
      authorize Catalog::ProductFamily.new, :create?
      respond_with Review.decide_new_family(organization: Current.organization, user: Current.user,
        group: params.require(:group), parent_id: params[:parent_id], name: params[:name],
        unit_id: params[:unit_id], out_of_market: out_of_market?)
    end

    private
      def out_of_market? = params[:out_of_market] == "1"

      def respond_with(result)
        if result.success?
          redirect_to review_groups_path(Current.organization), notice: t("review.decisions.create.assigned", group: result.value.description_group)
        else
          redirect_back fallback_location: review_groups_path(Current.organization), alert: failure_message(result)
        end
      end

      def failure_message(result)
        return result.details[:messages].to_sentence if result.error == :invalid_family

        t("review.decisions.create.#{result.error}")
      end
  end
end
