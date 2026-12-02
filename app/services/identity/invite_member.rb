module Identity
  # Suma a una persona a una empresa. Si no tiene cuenta, se la crea con una
  # contraseña aleatoria que nadie conoce: la define con el enlace de invitación.
  class InviteMember
    RANDOM_PASSWORD_LENGTH = 32

    def initialize(mailer: InvitationsMailer)
      @mailer = mailer
    end

    def call(organization:, email_address:, role:)
      email = User.normalize_value_for(:email_address, email_address.to_s)
      return Result.failure(:invalid_email) unless email.match?(URI::MailTo::EMAIL_REGEXP)
      return Result.failure(:invalid_role) unless Membership.roles.key?(role.to_s)

      membership, new_user = create_membership(organization, email, role)
      return Result.failure(:already_member) unless membership

      @mailer.invite(membership, new_user: new_user).deliver_later
      Result.ok(membership)
    rescue ActiveRecord::RecordNotUnique
      Result.failure(:already_member)
    end

    private
      def create_membership(organization, email, role)
        User.transaction do
          user = User.find_or_initialize_by(email_address: email)
          next if Membership.exists?(organization: organization, user: user)

          new_user = user.new_record?
          user.update!(password: SecureRandom.base58(RANDOM_PASSWORD_LENGTH)) if new_user

          [ Membership.create!(organization: organization, user: user, role: role), new_user ]
        end
      end
  end
end
