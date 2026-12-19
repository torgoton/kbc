require "test_helper"

# How each tile starts its Sub-phase (CONTEXT.md: Activation). Walks every tile class, so a new tile
# that isn't wired to a Sub-phase, or declared special or passive, fails here, not when a player clicks it.
class TileActivationTest < ActiveSupport::TestCase
  ALL = Dir[Rails.root.join("app/models/tiles/**/*_tile.rb")].map do |file|
    file.sub(%r{.*/app/models/}, "").delete_suffix(".rb").camelize.constantize
  end.select { |klass| klass < Tiles::Tile }.freeze

  # Base classes the Donation tiles share; never held by a player.
  ABSTRACT = [ Tiles::Nomad::DonationTile ].freeze
  TILES = (ALL - ABSTRACT).freeze

  # Tiles that don't take the generic build / settlement-move Sub-phase.
  OWN_PHASE = {
    "Tiles::Location::FortTile" => TurnPhase::FortPhase,
    "Tiles::Location::CanoeTile" => TurnPhase::CanoePhase,
    "Tiles::Location::CityHallTile" => TurnPhase::CityHallPhase,
    "Tiles::Location::BarracksTile" => TurnPhase::MeepleActionPhase,
    "Tiles::Location::WagonTile" => TurnPhase::MeepleMovementPhase,
    "Tiles::Location::LighthouseTile" => TurnPhase::MeepleMovementPhase,
    "Tiles::Location::ScoutCabinTile" => TurnPhase::ScoutPhase,
    "Tiles::Location::TempleTile" => TurnPhase::SetAsidePhase,
    "Tiles::Nomad::ResettlementTile" => TurnPhase::ResettlementPhase,
    "Tiles::Nomad::SwordTile" => TurnPhase::TargetedRemovalPhase
  }.freeze

  # Started by their own button and route (activate_*), or as a reaction, not by select_action.
  SPECIAL = %w[
    Tiles::Location::FortTile Tiles::Location::CanoeTile Tiles::Location::CathedralTile
    Tiles::Location::BazaarTile Tiles::Permanent::SpyNetworkTile Tiles::Nomad::OutpostTile
  ].freeze

  # No action of their own: an effect, a score, or the mandatory build.
  PASSIVE = %w[
    Tiles::Location::CrossroadsTile Tiles::Nomad::TreasureTile Tiles::Permanent::MandatoryTile
    Tiles::Bonus::FountainBonusTile Tiles::Bonus::TempleBonusTile
  ].freeze

  setup do
    @game = GameScenario.new.game
    @game.instantiate
  end

  test "the walk finds the tile classes" do
    assert_operator TILES.size, :>=, 50
  end

  test "every tile is registered under its klass name" do
    TILES.each do |klass|
      assert_equal klass, Tiles::Tile.for_klass(klass.new(0).klass_name), "#{klass.name} is missing from Boards::Board::TILE_CLASSES"
    end
  end

  test "every tile declares how it is activated" do
    TILES.each do |klass|
      expected = if SPECIAL.include?(klass.name) then :special
      elsif PASSIVE.include?(klass.name) then :passive
      else :phase
      end
      assert_equal expected, klass.new(0).activation, klass.name
    end
  end

  test "a tile's phase_class is its own phase, else the build or settlement-move phase it behaves as" do
    TILES.each do |klass|
      tile = klass.new(0)
      expected = OWN_PHASE[klass.name] ||
        if tile.builds_settlement? || tile.places_wall? then TurnPhase::TileBuildPhase
        elsif tile.moves_settlement? then TurnPhase::SettlementMovePhase
        end
      expected ? assert_equal(expected, tile.phase_class, klass.name) : assert_nil(tile.phase_class, klass.name)
    end
  end

  test "every tile that is selected starts a Sub-phase that deserializes back to the same phase" do
    TILES.map { |klass| klass.new(0) }.select { |tile| tile.activation == :phase }.each do |tile|
      phase = tile.selected_phase(game: @game, type: tile.tile_css_class)
      next if phase.is_a?(String) # refused, e.g. the Sword with no opponent to target

      assert_kind_of tile.phase_class, phase, tile.class.name
      assert_equal phase.class, TurnPhase.deserialize(phase.serialize).class, tile.class.name
    end
  end
end
