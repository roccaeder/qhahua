module Review
  # Guardar como regla lo decidido en un grupo, en dos pasos: primero se ve
  # cuántas filas y cuánto FOB cambiaría, después se confirma.
  class RulesController < ApplicationController
    include OrganizationContext

    before_action { authorize Catalog::ClassificationRule.new, :create? }

    def new
      @keywords = params[:keywords].to_s.squish
      @family_id = Integer(params[:family_id], exception: false)
      @family_label = Catalog.family_labels(Current.organization).value[@family_id]
      return redirect_back(fallback_location: review_groups_path(Current.organization), alert: t(".incomplete")) if @keywords.empty? || !@family_label

      @group = params[:group].to_s
      @impact = RuleImpactQuery.new.call(keywords: @keywords, family_id: @family_id)
    end

    def create
      result = Catalog.add_rule(organization: Current.organization, family_id: params[:family_id], keywords: params[:keywords])
      if result.success?
        redirect_to back_to_group, notice: t(".added")
      else
        redirect_to new_review_rule_path(Current.organization, rule_params), alert: result.details[:messages].to_sentence
      end
    end

    private
      def rule_params = params.permit(:keywords, :family_id, :group).to_h

      def back_to_group
        return review_groups_path(Current.organization) if params[:group].blank?

        review_group_path(Current.organization, name: params[:group])
      end
  end
end
