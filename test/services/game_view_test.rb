require "test_helper"

class GameViewTest < ActiveSupport::TestCase
  setup do
    @game = Game.create!(state: "waiting")
    @game.add_player(users(:chris))
    @game.add_player(users(:paula))
    @game.start
    @game.reload
    @engine = TurnEngine.new(@game)
    @tiles = %w[OasisTile FarmTile PaddockTile].map { |klass| { "klass" => klass, "from" => "[2, 7]", "used" => false } }
    @game.current_player.update!(tiles: @tiles)
  end

  test "works out each tile once and agrees with the engine" do
    view = GameView.new(@game)
    calls = 0
    view.instance_variable_get(:@engine).define_singleton_method(:tile_actionable?) { |tile| calls += 1; super(tile) }

    3.times { @tiles.each { |t| assert_equal @engine.tile_activatable?(t), view.tile_activatable?(t) } }
    assert_equal 3, calls
  end

  test "a used tile is never activatable, without asking the engine" do
    view = GameView.new(@game)
    view.instance_variable_get(:@engine).define_singleton_method(:tile_actionable?) { |_| raise "asked" }
    assert_not view.tile_activatable?(@tiles.first.merge("used" => true))
  end

  test "a new view notices when a tile stops being usable" do
    tile = @tiles.first
    @game.current_player.update!(tiles: [ tile ])
    before = GameView.new(@game).tile_activatable?(tile)
    @game.current_player.update!(tiles: [ tile.merge("used" => true) ])
    assert_not GameView.new(@game).tile_activatable?(tile.merge("used" => true))
    assert_equal @engine.tile_activatable?(tile), before
  end

  test "every query agrees with the engine" do
    view = GameView.new(@game)
    (GameView::QUERIES - %i[bazaar_entries spy_entries tile_used? outpost_activatable?]).each do |query|
      assert_equal @engine.public_send(query), view.public_send(query), query
    end
    tile = @tiles.first
    assert_equal @engine.tile_used?(tile), view.tile_used?(tile)
    assert_equal @engine.outpost_activatable?(tile), view.outpost_activatable?(tile)
    assert_equal @engine.bazaar_entries(@game.current_player), view.bazaar_entries(@game.current_player)
    assert_equal @engine.spy_entries(@game.current_player), view.spy_entries(@game.current_player)
  end

  test "every query is one the engine answers publicly" do
    GameView::QUERIES.each { |query| assert_respond_to @engine, query }
  end

  test "plays no moves" do
    view = GameView.new(@game)
    %i[click select_action end_turn undo_last_move remove_meeple select_meeple activate_tile
       end_tile_action confirm_canoe skip_canoe silo_choice choose_temple_piece game].each do |mutator|
      assert_not_respond_to view, mutator
    end
    assert_equal (GameView::QUERIES + GameView::PHASE_READS + %i[active_type tile_activatable?]).sort, GameView.public_instance_methods(false).sort
  end

  test "the views and partials ask a GameView only for what it answers, and never build an engine" do
    answered = GameView::QUERIES + GameView::PHASE_READS + %i[active_type tile_activatable?]
    files = Dir[Rails.root.join("app/views/**/*.erb")]
    asked = files.flat_map { |f| File.read(f).scan(/\bview\.(\w+[?]?)/).flatten }.uniq
    assert_empty asked - answered.map(&:to_s)
    assert_empty files.select { |f| File.read(f).match?(/TurnEngine|engine\b/) && !f.include?("credits") }
  end

  test "a game broadcast builds one engine, inside its view, however many panels it draws" do
    @game.instance_variable_set(:@my_games_stale, false) # dashboard rows are other pages, with their own views
    built = 0
    counting = true
    counter = Module.new { define_method(:new) { |*args| built += 1 if counting; super(*args) } }
    TurnEngine.singleton_class.prepend(counter)
    begin
      GameBroadcaster.new(@game).game_update
    ensure
      counting = false # a prepended module cannot be removed; stop it counting
    end
    assert_equal 1, built
  end

  test "reads what the active Sub-phase shows, from the phase" do
    @game.update!(current_action: { "type" => "quarry", "klass" => "QuarryTile", "remaining" => 2, "chosen_terrain" => "G", "outpost_active" => true })
    view = GameView.new(@game)
    assert_equal "quarry", view.active_type
    assert_equal 2, view.remaining
    assert_equal "G", view.chosen_terrain
    assert view.outpost_active?
    assert_nil view.budget
    assert_equal "QuarryTile", @game.active_klass
  end

  test "mandatory shows no tile progress" do
    view = GameView.new(@game)
    assert_equal "mandatory", view.active_type
    assert_nil view.remaining
    assert_nil view.fort_terrain
    assert_not view.outpost_active?
  end

  test "no view reaches into current_action" do
    offenders = Dir[Rails.root.join("app/views/**/*.erb")].select { |f| File.read(f).include?("current_action") }
    assert_empty offenders.map { |f| f.delete_prefix("#{Rails.root}/") }
  end
end
