module Identity
  class MembersController < ApplicationController
    # Evita que la invitación se use para enviar correo masivo.
    INVITATIONS_PER_MINUTE = 10

    include OrganizationContext
    rate_limit to: INVITATIONS_PER_MINUTE, within: 1.minute, only: :create,
      with: -> { redirect_to members_path(params[:slug]), alert: t("identity.members.errors.rate_limited") }

    before_action :set_membership, only: %i[ update destroy ]
    helper_method :assignable_roles

    def index
      authorize Membership, :index?
      @memberships = Current.organization.memberships.includes(:user).order(:created_at, :id)
    end

    def create
      authorize membership_with_role(params[:role]), :create?

      result = Identity.invite_member(
        organization: Current.organization, email_address: params[:email_address], role: params[:role]
      )
      redirect_with result, notice: t(".invited")
    end

    def update
      @membership.role = params[:role] # la policy compara el rol nuevo con el guardado
      authorize @membership, :update?

      redirect_with Identity.change_role(membership: @membership, role: params[:role]), notice: t(".updated")
    end

    def destroy
      authorize @membership, :destroy?

      redirect_with Identity.remove_member(membership: @membership), notice: t(".removed")
    end

    private
      # Solo membresías de la empresa actual: las de otra responden 404.
      def set_membership
        @membership = Current.organization.memberships.find(params[:id])
      end

      def membership_with_role(role)
        Membership.new(organization: Current.organization, role: role)
      end

      def assignable_roles
        Membership.roles.keys.select { |role| allowed_to?(membership_with_role(role), :create?) }
      end

      def redirect_with(result, notice:)
        flash_message = result.success? ? { notice: notice } : { alert: t("identity.members.errors.#{result.error}") }
        redirect_to path_after(result), status: :see_other, **flash_message
      end

      # Quien se quita o baja su propio rol puede quedarse sin acceso a esta pantalla.
      def path_after(result)
        changed_myself = result.success? && @membership&.user_id == Current.user.id
        changed_myself ? root_path : members_path(Current.organization)
      end
  end
end
