module Identity
  # La persona invitada define su contraseña desde el enlace del correo.
  class InvitationsController < ApplicationController
    layout "auth"
    allow_unauthenticated_access
    skip_authorization
    before_action :set_user_by_token
    rate_limit to: 10, within: 3.minutes, only: :update,
      with: -> { redirect_to new_session_path, alert: t("passwords.rate_limited") }

    def edit
    end

    def update
      # has_secure_password ignora una contraseña vacía: hay que exigirla aquí.
      if params[:password].present? && @user.update(params.permit(:password, :password_confirmation))
        @user.sessions.destroy_all
        redirect_to new_session_path, notice: t("identity.invitations.accepted")
      else
        redirect_to edit_invitation_path(params[:token]), alert: t("passwords.mismatch")
      end
    end

    private
      def set_user_by_token
        @user = User.find_by_token_for(:invitation, params[:token])
        redirect_to new_session_path, alert: t("identity.invitations.invalid_token") unless @user
      end
  end
end
