module Review
  # Pantalla "Calidad y revisión": los grupos pendientes, de más a menos FOB,
  # y el detalle de un grupo para asignarle una subcategoría.
  class GroupsController < ApplicationController
    include OrganizationContext

    before_action :load_family_labels

    def index
      authorize ReviewDecision.new, :index?
      @groups = PendingGroupsQuery.new.call
    end

    def show
      authorize ReviewDecision.new, :show?
      query = PendingGroupsQuery.new
      @group = query.find(params[:name].to_s)
      return redirect_to(review_groups_path(Current.organization), notice: t(".resolved")) unless @group

      @examples = query.examples(@group.name)
    end

    private
      def load_family_labels
        @family_labels = Catalog.family_labels(Current.organization).value
      end
  end
end
