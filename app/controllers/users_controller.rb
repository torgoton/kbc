class UsersController < ApplicationController
  allow_unauthenticated_access only: %i[ new create unapproved ]

  # GET /users/new
  def new
    @user = User.new
  end

  # POST /users
  def create
    @user = User.new(create_user_params)

    if @user.save
      AdminMailer.new_signup(@user).deliver_later
      redirect_to unapproved_users_url, notice: "User was successfully created."
    else
      render :new, status: :unprocessable_content
    end
  end

  private
    # Only allow a list of trusted parameters through.
    def create_user_params
      params.expect(user: [ :handle, :email_address, :password ])
    end
end
