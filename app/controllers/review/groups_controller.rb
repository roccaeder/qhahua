module Review
  # Pantalla "Calidad y revisión": los grupos pendientes, de más a menos FOB,
  # y el detalle de un grupo para asignarle una subcategoría.
  class GroupsController < ApplicationController
    include OrganizationContext

    RECENT_DECISIONS = 20

    before_action :load_family_labels

    def index
      authorize ReviewDecision.new, :index?
      query = PendingGroupsQuery.new
      @page = query.call(after: params[:after])
      @summary = query.summary
      @decisions = ReviewDecision.recent(RECENT_DECISIONS)
    end

    def show
      authorize ReviewDecision.new, :show?
      query = PendingGroupsQuery.new
      @group = query.find(params[:name].to_s)
      return redirect_to(review_groups_path(Current.organization), notice: t(".resolved")) unless @group

      @examples = query.examples(@group.name)
      @family_options = Catalog.family_form_options(Current.organization).value
    end

    private
      def load_family_labels
        @family_labels = Catalog.family_labels(Current.organization).value
      end
  end
end
