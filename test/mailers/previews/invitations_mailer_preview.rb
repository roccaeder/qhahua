# http://localhost:3000/rails/mailers/invitations_mailer
class InvitationsMailerPreview < ActionMailer::Preview
  def new_person
    InvitationsMailer.invite(Identity::Membership.first, new_user: true)
  end

  def person_with_account
    InvitationsMailer.invite(Identity::Membership.first, new_user: false)
  end
end
