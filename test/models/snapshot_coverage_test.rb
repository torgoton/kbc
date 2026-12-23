require "test_helper"

# Undo restores a snapshot (ADR-0002), and the snapshot is a hand-picked list. A new column must
# be decided here, or this fails: either undo restores it, or it deliberately does not.
class SnapshotCoverageTest < ActiveSupport::TestCase
  GAME_RESTORED = %w[board_contents deck discard mandatory_count current_action current_player_id stone_walls
                     interrupts turn_number end_trigger_count move_count].freeze
  GAME_NOT_RESTORED = {
    "id" => "identity", "created_at" => "bookkeeping", "updated_at" => "bookkeeping",
    "boards" => "set at start", "decree" => "set at start", "goals" => "set at start", "tasks" => "set at start",
    "options" => "set at start", "realtime" => "set at start", "speed" => "set at start",
    "removed_terrain" => "set at start", "invited_user_id" => "set before start", "name" => "set before start",
    "state" => "lifecycle", "completed_at" => "lifecycle", "scores" => "end of game only",
    "turn_started_at" => "the clock does not rewind"
  }.freeze
  PLAYER_RESTORED = %w[hand supply tiles taken_from bonus_scores].freeze
  PLAYER_NOT_RESTORED = {
    "id" => "identity", "created_at" => "bookkeeping", "updated_at" => "bookkeeping", "game_id" => "identity",
    "user_id" => "identity", "order" => "identity", "clock_started_at" => "the clock does not rewind",
    "time_remaining_ms" => "the clock does not rewind", "rating_before" => "end of game only",
    "rating_after" => "end of game only", "resigned_at" => "lifecycle",
    "notes" => "private jottings, not game state"
  }.freeze

  test "every games column is restored by undo or deliberately not" do
    assert_equal Game.column_names.sort, (GAME_RESTORED + GAME_NOT_RESTORED.keys).sort
  end

  test "every game_players column is restored by undo or deliberately not" do
    assert_equal GamePlayer.column_names.sort, (PLAYER_RESTORED + PLAYER_NOT_RESTORED.keys).sort
  end

  test "the snapshot carries what the lists say it restores" do
    scenario = GameScenario.new
    snapshot = scenario.game.capture_snapshot
    game_keys = GAME_RESTORED.map { |c| c == "current_player_id" ? "current_player_order" : c }
    assert_empty game_keys - snapshot.keys
    assert_empty PLAYER_RESTORED - snapshot["players"].first.keys
  end
end
