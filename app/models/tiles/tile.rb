module Tiles
  class Tile
    def creator = "override".freeze
    def class_description = "override".freeze

    def tile_description
      self.class.const_defined?(:DESCRIPTION) ? self.class::DESCRIPTION : "should be overridden"
    end

    BUILDABLE_TERRAIN = %w[C D F G T B H].freeze
    CATEGORIES = %w[permanent location nomad bonus].freeze

    attr_accessor :qty

    def initialize(qty)
      @qty = qty
    end

    def tile_css_class
      self.class.name.demodulize.delete_suffix("Tile").downcase
    end

    def tile_category
      return "permanent" if is_a?(Tiles::Permanent)
      return "location" if is_a?(Tiles::Location)
      return "nomad" if is_a?(Tiles::Nomad)
      "bonus" if is_a?(Tiles::Bonus)
    end

    def description
      "#{self.class.name.demodulize.delete_suffix("Tile")}<br>" \
      "#{self.tile_description}<br><br>" \
      "#{self.class_description}<br>"
    end

    def build_terrain = nil

    # Fixed set of terrains a tile may build on (Canoe Bonus), else nil.
    def build_terrains = nil

    # The holder, so a tile can check for the Bonus tile that modifies it.
    def with_player(game_player)
      @player = game_player
      self
    end

    def bonus_active?(klass) = @player&.bonus_tile_active?(klass) || false

    # Outpost waives adjacency only for a build on a named terrain: a fixed one (Farm, Donations,
    # Canoe Bonus), the played card (Oracle) or Fort's drawn card. Not Tavern, Tower, Village, Fountain.
    def outpost_applies? = builds_settlement? && !!(build_terrain || build_terrains || uses_played_terrain? || fort_tile?)

    # Klass of the Bonus tile awarded with the 2nd copy of this tile, if it has one.
    def bonus_tile_klass = nil

    def valid_destinations(from_row: nil, from_col: nil, board_contents:, player_order:, hand: nil, supply: Hash.new(0), budget: nil)
      terrain = build_terrain || hand
      return [] unless terrain

      excluding = (from_row && from_col) ? [ from_row, from_col ] : nil
      board_contents.buildable_cells_for(player_order, terrain, excluding: excluding)
    end

    def selectable_settlements(player_order:, board_contents:, hand: nil, supply: Hash.new(0), budget: nil)
      return [] unless moves_settlement?
      return [] unless valid_destinations(board_contents:, player_order:, hand:).any?
      board_contents.settlements_for(player_order).reject { |r, c| board_contents.city_hall_at?(r, c) }
    end

    def activatable?(player_order:, board_contents:, hand: nil, supply: Hash.new(0))
      valid_destinations(board_contents:, player_order:, hand:).any?
    end

    def builds_settlement?
      false
    end

    def moves_settlement?
      false
    end

    def nomad_tile?
      false
    end

    def places_wall?
      false
    end

    # --- Activation: how a held tile starts its Sub-phase (CONTEXT.md) ---------------------------
    # The Sub-phase this tile starts, or nil. By default a tile builds or moves a settlement; one
    # with a Sub-phase of its own overrides this and phase_args.
    def phase_class
      if builds_settlement? || places_wall?
        TurnPhase::TileBuildPhase
      elsif moves_settlement?
        TurnPhase::SettlementMovePhase
      end
    end

    # :phase   started by select_action, running phase_class;
    # :special started by its own button and route (activate_*) or as a reaction;
    # :passive has no action of its own.
    # A tile with no Sub-phase must say which of the other two it is.
    def activation
      phase_class ? :phase : raise(NotImplementedError, "#{self.class.name} must declare its activation")
    end

    # The tile's Sub-phase for select_action, or why it can't be selected (a String).
    def selected_phase(game:, type:)
      args = phase_args(game:, type:)
      args.is_a?(String) ? args : phase_class.new(**args)
    end

    # The key the tile goes by in a player's tiles and in a phase's "klass".
    def klass_name = self.class.name.demodulize

    def phase_args(game:, type:)
      args = { action_type: type, klass_name:, chosen_terrain: game.turn_phase.chosen_terrain }
      return args unless phase_class == TurnPhase::TileBuildPhase
      args.merge(remaining: (build_quota if repeats_build?), walls_placed: (0 if places_wall?))
    end

    # Temple: take one of your settlements off the board to build next turn.
    # Canoe: a reaction to a location being emptied.
    def canoe_tile?
      false
    end

    def sets_aside_settlement?
      false
    end

    def places_meeple?
      false
    end

    def places_city_hall?
      false
    end

    def meeple_kind = nil

    def on_pickup(game_player:)
      nil
    end

    def outpost_tile?
      false
    end

    def sword_tile?
      false
    end

    def fort_tile?
      false
    end

    # Bazaar copies the action of another location tile. Canoe (a reaction) and the Bazaar itself
    # opt out; Crossroads has no action to take, only an effect to repeat.
    def bazaar_tile?
      false
    end

    # Spy Network uses a location tile of the opponent to the right.
    def spy_network_tile?
      false
    end

    def bazaar_copyable?
      is_a?(Tiles::Location)
    end

    def passive_effect?
      false
    end

    # Scout Cabin: places Scout tokens instead of settlements.
    def places_scouts?
      false
    end

    # A tile whose action can be canceled before it does anything, and once begun is ended
    # with End action as a move of its own (Cathedral, Scout Cabin).
    def cancellable_action?
      false
    end

    # Cathedral: spends the holder's Cathedral count, one per settlement built.
    def cathedral_tile?
      false
    end

    # Settlement movement with a per-turn budget (ResettlementTile), as opposed
    # to the single-step movers handled by SettlementMovePhase.
    def resettles?
      false
    end

    # Grants more than one settlement build in a row (DonationTile); build_quota
    # is how many.
    def repeats_build?
      false
    end

    def build_quota
      1
    end

    # A nomad tile that is consumed for points the instant it is picked up
    # returns [goal, points] here (TreasureTile); tiles that are instead held
    # with an expiry return nil.
    def pickup_score
      nil
    end

    def crossroads_tile?
      false
    end

    def uses_played_terrain?
      false
    end

    # Returns the terrain key that constrains the move destination, or nil if unconstrained.
    # Subclasses override this (e.g. BarnTile returns hand, HarborTile returns "W").
    def move_terrain(hand:) = nil

    # Human-readable description of what the player must do with this tile. `hand` is the
    # terrain(s) the card(s) allow: one once locked for the turn, else every held terrain.
    # A tile with an ACTION_MESSAGE ("%{player} must ...") uses it verbatim.
    def action_message(player_handle:, terrain_names:, hand: nil)
      return format(self.class::ACTION_MESSAGE, player: player_handle) if self.class.const_defined?(:ACTION_MESSAGE)
      if moves_settlement?
        terrain = terrain_phrase(move_terrain(hand:), terrain_names)
        msg = "#{player_handle} must move a settlement"
        terrain ? "#{msg} to a #{terrain} hex" : msg
      else
        terrain = terrain_phrase(build_terrain || hand, terrain_names)
        terrain ? "#{player_handle} must build on a #{terrain} hex" : "#{player_handle} must build"
      end
    end

    def terrain_phrase(terrains, names)
      Array(terrains).map { |t| names[t] }.presence&.to_sentence(two_words_connector: " or ", last_word_connector: ", or ")
    end

    def self.for_klass(name)
      "Tiles::#{name}".safe_constantize || Boards::Board::TILE_CLASSES[name]
    end

    def self.from_hash(hash)
      tile_class = for_klass(hash["klass"])
      raise ArgumentError, "Unknown tile class: #{hash['klass']}" unless tile_class
      tile_class.new(0)
    end
  end
end
