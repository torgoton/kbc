# What a page or broadcast asks of a game while it is drawn: the queries the partials make, and
# nothing that plays a move. Build one per render: it remembers which tiles are usable, which is
# costly and asked by every player panel, so it must not outlive the state it was built from.
class GameView
  QUERIES = %i[
    bazaar_entries buildable_cells canoe_confirmation? canoe_reaction? city_hall_clusters
    outpost_activatable? silo_prompt? spy_entries temple_piece_choices tile_action_endable?
    tile_used? turn_endable? turn_state undo_allowed? unspent_tile_count
  ].freeze

  # What the active Sub-phase shows: the partials read these, never the raw current_action.
  PHASE_READS = %i[chosen_terrain fort_terrain outpost_active? remaining budget from].freeze

  def initialize(game)
    @engine = TurnEngine.new(game)
    @phase = game.turn_phase
    @activatable = {}
  end

  PHASE_READS.each { |read| define_method(read) { @phase.public_send(read) } }
  def active_type = @phase.type

  QUERIES.each do |query|
    define_method(query) { |*args| @engine.public_send(query, *args) }
  end

  def tile_activatable?(tile)
    return false if tile["used"]
    @activatable.fetch(tile) { @activatable[tile] = @engine.tile_activatable?(tile) }
  end
end
