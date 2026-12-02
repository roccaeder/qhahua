class InvitationsMailer < ApplicationMailer
  # Persona nueva: enlace para definir su contraseña. Con cuenta: enlace al login.
  def invite(membership, new_user:)
    @user = membership.user
    @organization = membership.organization
    @role = membership.role
    @new_user = new_user

    mail to: @user.email_address,
      subject: t("invitations_mailer.invite.subject", organization: @organization.name)
  end
end
