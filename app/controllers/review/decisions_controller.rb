module Review
  # Asigna un grupo a una subcategoría (existente o nueva), lo separa, lo deja
  # sin clasificar, fusiona varios o deshace una decisión, y vuelve a la lista.
  class DecisionsController < ApplicationController
    include OrganizationContext

    before_action(except: :revert) { authorize ReviewDecision.new, :create? }

    def create
      respond_with Review.decide(organization: Current.organization, user: Current.user,
        group: params.require(:group), family_id: params[:family_id], descriptions: chosen_descriptions,
        out_of_market: out_of_market?)
    end

    # El grupo es un producto que el catálogo no tiene: se crea la subcategoría.
    def create_with_new_family
      authorize Catalog::ProductFamily.new, :create?
      respond_with Review.decide_new_family(organization: Current.organization, user: Current.user,
        group: params.require(:group), parent_id: params[:parent_id], name: params[:name],
        unit_id: params[:unit_id], out_of_market: out_of_market?)
    end

    def dismiss
      result = Review.dismiss(organization: Current.organization, user: Current.user,
        group: params.require(:group), descriptions: chosen_descriptions)
      return redirect_to(review_groups_path(Current.organization), notice: t(".dismissed", group: result.value.description_group)) if result.success?

      redirect_back fallback_location: review_groups_path(Current.organization), alert: failure_message(result)
    end

    def merge
      result = Review.merge_groups(organization: Current.organization, user: Current.user,
        groups: params[:groups], family_id: params[:family_id], out_of_market: out_of_market?)
      return redirect_to(review_groups_path(Current.organization), notice: t(".merged", count: result.value.size)) if result.success?

      redirect_back fallback_location: review_groups_path(Current.organization), alert: failure_message(result)
    end

    def revert
      decision = ReviewDecision.find(params[:id])
      authorize decision, :revert?
      result = Review.revert(organization: Current.organization, user: Current.user, decision: decision)
      flash_type, message = result.success? ? [ :notice, t(".reverted", group: decision.description_group) ] : [ :alert, t(".#{result.error}") ]
      redirect_to review_groups_path(Current.organization), flash_type => message
    end

    private
      def out_of_market? = params[:out_of_market] == "1"

      # El formulario del grupo marca cada descripción; sin la marca se asigna
      # el grupo entero. Si desmarcan todas, no se asigna nada.
      def chosen_descriptions
        Array(params[:descriptions]) if params[:pick_descriptions] == "1"
      end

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
