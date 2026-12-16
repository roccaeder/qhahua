module Review
  # Asigna un grupo a una subcategoría y vuelve a la lista de grupos.
  class DecisionsController < ApplicationController
    include OrganizationContext

    def create
      authorize ReviewDecision.new, :create?
      result = Review.decide(organization: Current.organization, user: Current.user,
        group: params.require(:group), family_id: params[:family_id])

      if result.success?
        redirect_to review_groups_path(Current.organization), notice: t(".assigned", group: result.value.description_group)
      else
        redirect_back fallback_location: review_groups_path(Current.organization), alert: t(".#{result.error}")
      end
    end
  end
end
