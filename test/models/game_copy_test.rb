require "test_helper"

class GameCopyTest < ActiveSupport::TestCase
  def new_game(options)
    game = Game.new(state: "waiting", options:)
    game.add_player(users(:chris))
    game.add_player(users(:jules))
    game.save!
    game
  end

  def ended(options, **start)
    game = new_game(options)
    game.start(true, start)
    game.update_columns(state: "completed")
    game.reload
  end

  def copy_of(source) = new_game(GameCopy.options(source)).tap(&:start).reload

  def tiles(game)
    game.board_contents.occupied.map { |r, c| [ r, c, game.board_contents.tile_klass(r, c), game.board_contents.tile_qty(r, c) ] }.sort
  end

  def cards(game) = (game.deck + game.discard + game.game_players.flat_map(&:hand)).sort

  def assert_same_deal(source, copy)
    %i[boards goals tasks removed_terrain].each { |a| assert_equal [ source.public_send(a) ], [ copy.public_send(a) ], a.to_s }
    assert_equal [ source.decree.as_json ], [ copy.decree.as_json ]
    assert_equal tiles(source), tiles(copy)
  end

  test "Native Soil, Scouts and Nomad tiles are all dealt again" do
    source = ended({ "expansions" => %w[nomads marshlands crossroads], "decree" => "native_soil",
                     "setup" => GameSetup.clean(name: "Custom", goals: [ "scouts" ]) }, include_boards: [ 8 ])
    copy = copy_of(source)
    assert_same_deal source, copy
    assert_equal cards(source).size, cards(copy).size
    removed = [ source.native_soil, source.removed_terrain ]
    assert cards(copy).none? { |card| removed.any? { |t| card.include?(t) } }
  end

  %w[island volcano ferry caves capitol].each do |decree|
    test "#{decree} is dealt in the same place" do
      source = ended({ "decree" => decree })
      assert_same_deal source, copy_of(source)
    end
  end

  test "a random decree is copied as dealt, none included" do
    source = ended({ "decree" => "sometimes" })
    source.update_columns(decree: nil)
    assert_nil copy_of(source.reload).decree
  end

  test "a copy of a copy deals the same, labelled from the copy it came from" do
    first = copy_of(ended({ "expansions" => %w[nomads marshlands], "decree" => "native_soil" }, include_boards: [ 8 ]))
    first.update_columns(state: "completed")
    second = copy_of(first.reload)
    assert_same_deal first, second
    assert_equal first.id, second.copied["of"]
  end

  test "labelled as a copy" do
    source = ended({})
    assert_includes copy_of(source).options_label, "Copy of Game #{source.id}"
  end

  test "no copy of an unfinished game or one without its opening" do
    game = new_game({})
    game.start
    assert_nil GameCopy.from(game)
    game.update_columns(state: "completed")
    game.moves.where(action: "populate_boards").delete_all
    assert_nil GameCopy.from(game.reload)
  end
end
