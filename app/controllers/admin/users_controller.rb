class Admin::UsersController < Admin::BaseController
  def show
    @user = User.find(params.expect(:id))
    @completed_games = @user.completed_games.includes(game_players: :player)
  end

  def update
    @user = User.find(params.expect(:id))
    @user.update!(approved: params.expect(user: :approved).require(:approved))
    respond_to do |format|
      format.turbo_stream
      format.html { redirect_to admin_path }
    end
  end
end
