require "test_helper"

class GameNextGameTest < ActiveSupport::TestCase
  setup do
    # Use exemplar user to avoid fixture interference
    @user = users(:exemplar)
    @other = users(:chris)
  end

  test "next_game_for_user returns the lowest-ID game where it's the user's turn" do
    # Create three games where @user is a player
    game1 = Game.create!(state: "playing", options: {}, interrupts: [])
    game1.add_player(@user)
    game1.add_player(@other)
    game1.update!(current_player_id: GamePlayer.find_by!(game_id: game1.id, user_id: @other.id).id)

    game2 = Game.create!(state: "playing", options: {}, interrupts: [])
    game2.add_player(@user)
    game2.add_player(@other)
    game2.update!(current_player_id: GamePlayer.find_by!(game_id: game2.id, user_id: @user.id).id)

    game3 = Game.create!(state: "playing", options: {}, interrupts: [])
    game3.add_player(@user)
    game3.add_player(@other)
    game3.update!(current_player_id: GamePlayer.find_by!(game_id: game3.id, user_id: @user.id).id)

    # @user has turns in game2 and game3; should return game2 (lowest ID)
    assert_equal game2, Game.next_game_for_user(@user)
  end

  test "next_game_for_user returns nil if no games have user's turn" do
    game = Game.create!(state: "playing", options: {}, interrupts: [])
    game.add_player(@user)
    game.add_player(@other)
    game.update!(current_player_id: GamePlayer.find_by!(game_id: game.id, user_id: @other.id).id)

    assert_nil Game.next_game_for_user(@user)
  end

  test "next_game_for_user ignores completed games" do
    completed = Game.create!(state: "completed", options: {}, interrupts: [])
    completed.add_player(@user)
    completed.add_player(@other)
    completed.update!(current_player_id: GamePlayer.find_by!(game_id: completed.id, user_id: @user.id).id)

    playing = Game.create!(state: "playing", options: {}, interrupts: [])
    playing.add_player(@user)
    playing.add_player(@other)
    playing.update!(current_player_id: GamePlayer.find_by!(game_id: playing.id, user_id: @user.id).id)

    # Only the playing game should be returned
    assert_equal playing, Game.next_game_for_user(@user)
  end
end
