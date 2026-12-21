module Boards
  # Terrain abbreviations
  # B (Bog) Marshland
  # C Canyon
  # D Desert
  # F Flowers
  # G Grassland
  # H (Harvest) Farmland
  # L Location - Gold
  # M Mountain
  # S Silver - Castle, Nomad, Palace, Silo
  # T (Timberland) Forest
  # W Water
  class BoardSection
    SECTIONS = [
      # 0: Farm
      {
        map: [
          "DDCWWTTTGG",
          "DSCWTTTLGG",
          "CCCFFFTCFF",
          "CCFFWDDCCF",
          "CGGWFFDDCC",
          "GGLFWFWDDC",
          "GGGTFFWWDD",
          "GGTTMWWWDW",
          "GMTTWWWWWW",
          "TTTWWWWWWW"
        ],
        silver_hexes: [
          { r: 1, c: 1, k: "Castle" }
        ],
        location_hexes: [
          { r: 1, c: 7, k: "Farm" },
          { r: 5, c: 2, k: "Farm" }
        ]
      },
      # 1: Oasis
      {
        map: [
          "DDCWWTTGGG",
          "DCWFFTTTGG",
          "DDWFFTTLFG",
          "WWWFGTFFFF",
          "WWWWGGGGFF",
          "WTTWGGCCDC",
          "WTCTWGCCDC",
          "WSCFWLDDCW",
          "WWCFWWWDDW",
          "WWWWWWWWWW"
        ],
        silver_hexes: [
          { r: 7, c: 1, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 7, k: "Oasis" },
          { r: 7, c: 5, k: "Oasis" }
        ]
      },
      # 2: Oracle
      {
        map: [
          "GGGTTWGTTT",
          "GGGSTWGTTT",
          "GFFGTTWGGT",
          "FFCGTWFLTT",
          "FFFCCWFFWW",
          "MMCGGWWWDD",
          "CCCMGFFFDD",
          "CCSDMDFFCC",
          "WWWDDDDMCC",
          "WWWWDDDDDC"
        ],
        silver_hexes: [
          { r: 1, c: 3, k: "Castle" },
          { r: 7, c: 2, k: "Castle" }
        ],
        location_hexes: [
          { r: 3, c: 7, k: "Oracle" }
        ]
      },
      # 3: Tower
      {
        map: [
          "TTTTMMGMCC",
          "TMTTFGMMMC",
          "FFTFFFGGWM",
          "DFFFWLGWMM",
          "DDDDFWGWCC",
          "DCDDDWWCGC",
          "DDCDDWFSGC",
          "CCLDWFFFGG",
          "DCWWWTTFGG",
          "DCCWTTTGGG"
        ],
        silver_hexes: [
          { r: 6, c: 7, k: "Castle" }
        ],
        location_hexes: [
          { r: 3, c: 5, k: "Tower" },
          { r: 7, c: 2, k: "Tower" }
        ]
      },
      # 4: Tavern
      {
        map: [
          "FDDMMDDCCC",
          "FFDDDMMCCC",
          "FFFFFFFMMM",
          "WWFSGGTTMM",
          "FFWWGGGTTC",
          "FCCWGTTCCC",
          "DFLCWTTLCG",
          "DDCWTTGGGG",
          "DDDWTTTGGG",
          "DDWWTTTGGG"
        ],
        silver_hexes: [
          { r: 3, c: 3, k: "Castle" }
        ],
        location_hexes: [
          { r: 6, c: 2, k: "Tavern" },
          { r: 6, c: 7, k: "Tavern" }
        ]
      },
      # 5: Paddock
      {
        map: [
          "CCCDDWDDDD",
          "MMCDDWDDDD",
          "MMCMMWDDLF",
          "MCMMWMDFFF",
          "CCTTWMMCFF",
          "CTTWCCCMFF",
          "CLTTWFFFFF",
          "GGTWGSGFGT",
          "GGTTWGGGGT",
          "GGTTWGGGTT"
        ],
        silver_hexes: [
          { r: 7, c: 5, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 8, k: "Paddock" },
          { r: 6, c: 1, k: "Paddock" }
        ]
      },
      # 6: Barn
      {
        map: [
          "CDDDDDDDDD",
          "CCCDDDDDCD",
          "MMMDMMLDDC",
          "CMMMMMFFCC",
          "CCCMMWFFFC",
          "GCCCMFFWTC",
          "GGLTTFWFFT",
          "GGTTFFGSTT",
          "GGGTTWGGTT",
          "GGGTWGGTTT"
        ],
        silver_hexes: [
          { r: 7, c: 7, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 6, k: "Barn" },
          { r: 6, c: 2, k: "Barn" }
        ]
      },
      # 7: Harbor
      {
        map: [
          "GGTTTWGTTF",
          "GFTTWGTTFF",
          "GFFTWGGFFF",
          "FFTTWGMFDD",
          "CFSTWGDDDD",
          "CCTWGGMMDD",
          "CCWWWGDDDC",
          "WWGGWWLCMC",
          "WDSGWMWCCC",
          "WDDWWWWCCC"
        ],
        silver_hexes: [
          { r: 4, c: 2, k: "Castle" },
          { r: 8, c: 2, k: "Castle" }
        ],
        location_hexes: [
          { r: 7, c: 6, k: "Harbor" }
        ]
      },
      # 8: Caravan
      {
        map: [
          "WWGGWWWFFF",
          "WGGTWWWFFF",
          "WWWGTWWDDF",
          "TTWSTWDMFF",
          "TTTWWWDDGG",
          "TTTTCDGGGG",
          "TTLCCCGGMG",
          "TCCCCGLDDG",
          "CMCCCFFFDD",
          "CCCFFFFDDD"
        ],
        silver_hexes: [
          { r: 3, c: 3, k: "Nomad" }
        ],
        location_hexes: [
          { r: 6, c: 2, k: "Caravan" },
          { r: 7, c: 6, k: "Caravan" }
        ]
      },
      # 9: Garden
      {
        map: [
          "CCCWWWWDDD",
          "CCCWLFDDMD",
          "CCCCCCFDMD",
          "CGGCCMFMDD",
          "CGGGDMMFFF",
          "TFGLDDFFFF",
          "TTFFDMFGGF",
          "TTMFMTSGGG",
          "TMTTTTWWGG",
          "TTTTWWWGGG"
        ],
        silver_hexes: [
          { r: 7, c: 6, k: "Nomad" }
        ],
        location_hexes: [
          { r: 1, c: 4, k: "Garden" },
          { r: 5, c: 3, k: "Garden" }
        ]
      },
      # 10: Quarry
      {
        map: [
          "GGGWWWMCCC",
          "GGWTDWWWCC",
          "GMWTLDDDWM",
          "FWTTCCDFFF",
          "FWGGCCDDMF",
          "FWSGCCDSFF",
          "FFWGCCCFFF",
          "DWGGCSTTFF",
          "DDWWGTTMTT",
          "DDDWWTMTTT"
        ],
        silver_hexes: [
          { r: 5, c: 2, k: "Nomad" },
          { r: 5, c: 7, k: "Nomad" },
          { r: 7, c: 5, k: "Nomad" }
        ],
        location_hexes: [
          { r: 2, c: 4, k: "Quarry" }
        ]
      },
      # 11: Village
      {
        map: [
          "DDDDDDDGGG",
          "DDDMDFFFGG",
          "DMDDDFWFGT",
          "CFWDSWFTTT",
          "CFFWWWFLCT",
          "CFFFWWFCCC",
          "CCCLTWWFMC",
          "GCGGTWFCCC",
          "GGGGTTTTCM",
          "GGGTTTTTMM"
        ],
        silver_hexes: [
          { r: 3, c: 4, k: "Nomad" }
        ],
        location_hexes: [
          { r: 4, c: 7, k: "Village" },
          { r: 6, c: 3, k: "Village" }
        ]
      },
      # 12: Lighthouse / Forester's Lodge
      {
        map: [
          "TTTTWWFFFF",
          "TTTTWDFFFF",
          "CTTTTWDSDM",
          "CCLTWDDDDW",
          "CCCCWWWWWW",
          "WWWWWWDDDW",
          "FFFFWGLDDD",
          "FMGWGGGGMC",
          "FGGWGGGCMC",
          "GGGWWWCCCC"
        ],
        silver_hexes: [
          { r: 2, c: 7, k: "Castle" }
        ],
        location_hexes: [
          { r: 6, c: 6, k: "Lighthouse" },
          { r: 3, c: 2, k: "ForestersLodge" }
        ]
      },
      # 13: Barracks / Crossroads
      {
        map: [
          "GGTTWWTTGG",
          "GGTTWGGCGG",
          "GFFTTTTCCG",
          "FFFLDTTCCC",
          "FFFFFDTLMC",
          "FFFDDMCCCC",
          "FFFMDDDCCC",
          "FFDDSDDCMC",
          "GGDDDWWDGG",
          "GGDWWWDDGG"
        ],
        silver_hexes: [
          { r: 7, c: 4, k: "Castle" }
        ],
        location_hexes: [
          { r: 3, c: 3, k: "Barracks" },
          { r: 4, c: 7, k: "Crossroads" }
        ]
      },
      # 14: City Hall / Fort
      {
        map: [
          "TTTTWWDDDD",
          "TTFFFGGDDD",
          "MMTFFLGMCD",
          "TTMMGGGCCM",
          "TTSFGMMCCC",
          "TTTFMMCCMC",
          "MMTFFFLCCC",
          "FFFMGGDWCM",
          "FFWGGGDDDD",
          "FGGGGGGDDD"
        ],
        silver_hexes: [
          { r: 4, c: 2, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 5, k: "CityHall" },
          { r: 6, c: 6, k: "Fort" }
        ]
      },
      # 15: Monastery / Wagon
      {
        map: [
          "MDDDMWMGGG",
          "DDDMWFFFGG",
          "DDDDWFFLGW",
          "MCDDWFFGWW",
          "MCCDDWFWWW",
          "MCCGGWWCCC",
          "CCCSGTTTCC",
          "CFGGGTTTCM",
          "FFFGTTTTLM",
          "FFTTTTMMMM"
        ],
        silver_hexes: [
          { r: 6, c: 3, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 7, k: "Monastery" },
          { r: 8, c: 8, k: "Wagon" }
        ]
      },
      # 16: Temple
      {
        map: [
          "WWWCCCGGGD",
          "WWTTCCGGDD",
          "WFSTTTCCMD",
          "DFMTTTCCGG",
          "DDFFTTLGGG",
          "DDDFFBBBGG",
          "DFFFBFBMBG",
          "WFFLBBBBWW",
          "WWWBBWBBWW",
          "WWWWWWWWWW"
        ],
        silver_hexes: [
          { r: 2, c: 2, k: "Palace" }
        ],
        location_hexes: [
          { r: 4, c: 6, k: "Temple" },
          { r: 7, c: 3, k: "Temple" }
        ]
      },
      # 17: Refuge
      {
        map: [
          "MMMDDMMMDD",
          "MLFWDDDDDD",
          "CTTFFWWWDD",
          "CTWFWFBWDM",
          "CCTBFFSBWF",
          "CTTBBGBWFF",
          "CMTBBGGWFF",
          "GTTTBWGFCC",
          "GGGTLBGMCC",
          "GGGBBGGGCC"
        ],
        silver_hexes: [
          { r: 4, c: 6, k: "Palace" }
        ],
        location_hexes: [
          { r: 1, c: 1, k: "Refuge" },
          { r: 8, c: 4, k: "Refuge" }
        ]
      },
      # 18: Canoe
      {
        map: [
          "DDDDFFFGGG",
          "DMFFWBFGTG",
          "DMLFFBBMTT",
          "DMDWWWBTTW",
          "WDDWMBWWWW",
          "WWWBBBTTTT",
          "MCGGBWBTLM",
          "MCGSBBBGGC",
          "MCCFFFWBGC",
          "MMCFFGGGCC"
        ],
        silver_hexes: [
          { r: 7, c: 3, k: "Palace" }
        ],
        location_hexes: [
          { r: 2, c: 2, k: "Canoe" },
          { r: 6, c: 8, k: "Canoe" }
        ]
      },
      # 19: Fountain
      {
        map: [
          "CCCCDDDDMM",
          "CCCDDDWDMM",
          "CTWCDDGGLM",
          "TTTSGDGMCM",
          "TBTFBGGMMC",
          "BTFFBGMCMC",
          "TTBFFMMCCM",
          "TBFFFFLGCG",
          "TTTBWFBBGG",
          "TTTBFFFFGG"
        ],
        silver_hexes: [
          { r: 3, c: 3, k: "Palace" }
        ],
        location_hexes: [
          { r: 2, c: 8, k: "Fountain" },
          { r: 7, c: 6, k: "Fountain" }
        ]
      },
      # 20: Bazaar/Water Mill
      {
        map: [
          "GGTMWWFFGG",
          "GMTTWFFGGG",
          "GTTTTWFFMG",
          "MTLTWFLFFG",
          "TTTCWWFDFD",
          "MCCWWWDDDD",
          "MCCHHHHHDM",
          "MCHHSHHHDD",
          "CCCHHHWWDD",
          "CMCWWWWDDD"
        ],
        silver_hexes: [
          { r: 7, c: 4, k: "Silo" }
        ],
        location_hexes: [
          { r: 3, c: 6, k: "Bazaar" },
          { r: 3, c: 2, k: "WaterMill" }
        ]
      },
      # 21: Mountain Station/Scout Cabin
      {
        map: [
          "TTTTTTFFFH",
          "TTTTTFFFHH",
          "MMTLFFFFHH",
          "GMMMMFFWHH",
          "GGGLWMFWWH",
          "GWCCWWWWHH",
          "CCCMMMDSHH",
          "MMMSMDDGHH",
          "DDDDCCDGGG",
          "DDCCCDDGGG"
        ],
        silver_hexes: [
          { r: 6, c: 7, k: "Silo" },
          { r: 7, c: 3, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 3, k: "MountainStation" },
          { r: 4, c: 3, k: "ScoutCabin" }
        ]
      },
      # 22: Cathedral/Watchtower
      {
        map: [
          "TTTFFFGGGG",
          "TTFFFMGWGG",
          "FFFFFFDDWD",
          "DDHSFMDDDD",
          "DWHHHMCLDM",
          "DWHMMMCCCC",
          "DDHHHTMCCC",
          "HHGHLTTCWC",
          "HHGGGWTTWC",
          "GGGWWWTTCC"
        ],
        silver_hexes: [
          { r: 3, c: 3, k: "Silo" }
        ],
        location_hexes: [
          { r: 7, c: 4, k: "Cathedral" },
          { r: 4, c: 7, k: "Watchtower" }
        ]
      },
      # 23: University/Palisade
      {
        map: [
          "GGGGCCTTTH",
          "TGGCMCTHHH",
          "TTGMMCFMHH",
          "TTLMMCFFFH",
          "TTMMCCCFWW",
          "TDMMCLFWGW",
          "TDMDDHHWGG",
          "DDDHHHWSFG",
          "CDDDHHWFFG",
          "CCDDWWFFFG"
        ],
        silver_hexes: [
          { r: 7, c: 7, k: "Silo" }
        ],
        location_hexes: [
          { r: 3, c: 2, k: "University" },
          { r: 5, c: 5, k: "Palisade" }
        ]
      },
      # HIDDEN SECTION - used for testing, not actually in the game
      {
        map: [
          "WWWWWWWWWW",
          "WBBBBBBBBW",
          "WCCLLLLCCW",
          "WDDLLLLDDW",
          "WFSFFFFSFW",
          "WGGGGGGGGW",
          "WMMMMMMMMW",
          "WPPPPPPPPW",
          "WTTTTTTTTW",
          "WWWWWWWWWW"
        ],
        silver_hexes: [
          { r: 4, c: 2, k: "Castle" },
          { r: 4, c: 7, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 3, k: "Paddock" },
          { r: 2, c: 4, k: "Farm" },
          { r: 2, c: 5, k: "Barn" },
          { r: 2, c: 6, k: "Tavern" },
          { r: 3, c: 3, k: "Harbor" },
          { r: 3, c: 4, k: "Tower" },
          { r: 3, c: 5, k: "Oasis" },
          { r: 3, c: 6, k: "Oracle" }
        ]
      },
      {
        map: [
          "WWWWWWWWWW",
          "WBBBBBBBBW",
          "WCCCCCCCCW",
          "WDSSSSSSDW",
          "WFSSSSSSFW",
          "WGSSSSSSGW",
          "WMMMMMMMMW",
          "WPPPPPPPPW",
          "WTTTTTTTTW",
          "WWWWWWWWWW"
        ],
        silver_hexes: [
          { r: 3, c: 2, k: "Nomad" },
          { r: 3, c: 3, k: "Nomad" },
          { r: 3, c: 4, k: "Nomad" },
          { r: 3, c: 5, k: "Nomad" },
          { r: 3, c: 6, k: "Nomad" },
          { r: 4, c: 2, k: "Nomad" },
          { r: 4, c: 3, k: "Nomad" },
          { r: 4, c: 4, k: "Nomad" },
          { r: 4, c: 5, k: "Nomad" },
          { r: 4, c: 6, k: "Nomad" },
          { r: 5, c: 2, k: "Nomad" },
          { r: 5, c: 3, k: "Nomad" },
          { r: 5, c: 4, k: "Nomad" },
          { r: 5, c: 5, k: "Nomad" },
          { r: 5, c: 6, k: "Nomad" }
        ],
        location_hexes: []
      },
      {
        map: [
          "WWWWWWWWWW",
          "WBBBBBBBBW",
          "WCCLLLLCCW",
          "WDDLLLLDDW",
          "WFSFFFFSFW",
          "WGGGGGGGGW",
          "WMMMMMMMMW",
          "WPPPPPPPPW",
          "WTTTTTTTTW",
          "WWWWWWWWWW"
        ],
        silver_hexes: [
          { r: 4, c: 2, k: "Castle" },
          { r: 4, c: 7, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 3, k: "Caravan" },
          { r: 2, c: 4, k: "Garden" },
          { r: 2, c: 5, k: "Quarry" },
          { r: 2, c: 6, k: "Village" },
          { r: 3, c: 3, k: "Harbor" },
          { r: 3, c: 4, k: "Tower" },
          { r: 3, c: 5, k: "Oasis" },
          { r: 3, c: 6, k: "Oracle" }
        ]
      },
      {
        map: [
          "WWWWWWWWWW",
          "WBBBBBBBBW",
          "WCCLLLLCCW",
          "WDDLLLLDDW",
          "WFSFFFFSFW",
          "WGGGGGGGGW",
          "WMMMMMMMMW",
          "WPPPPPPPPW",
          "WTTTTTTTTW",
          "WWWWWWWWWW"
        ],
        silver_hexes: [
          { r: 4, c: 2, k: "Castle" },
          { r: 4, c: 7, k: "Castle" }
        ],
        location_hexes: [
          { r: 2, c: 3, k: "Lighthouse" },
          { r: 2, c: 4, k: "ForestersLodge" },
          { r: 2, c: 5, k: "Barracks" },
          { r: 2, c: 6, k: "Crossroads" },
          { r: 3, c: 3, k: "CityHall" },
          { r: 3, c: 4, k: "Fort" },
          { r: 3, c: 5, k: "Monastery" },
          { r: 3, c: 6, k: "Wagon" }
        ]
      }
    ].freeze
    LAST_SECTION = 23
    # The 4 test-only sections follow the Harvest sections (20-23).
    HIDDEN_SECTIONS = (24..27).to_a.freeze

    SILVER_HEX_KINDS = {
      "Castle" => {
        css_class: "terrain-castlehex",
        description: "Castle - 3 points if you have an adjacent settlement"
      },
      "Capitol" => {
        css_class: "terrain-capitolhex",
        description: "Capitol - 1 point for each of your settlements 1 or 2 hexes away"
      },
      "Nomad"  => {
        css_class: "terrain-nomad",
        description: nil # populated by a tile
      },
      "Palace" => {
        css_class: "terrain-palacehex",
        description: "Palace - 5 points for the most adjacent settlements"
      },
      "Silo"   => {
        css_class: "terrain-silo",
        description: "Silo - if adjacent, build or move 3 pieces after all normal turns"
      }
    }.freeze

    attr_accessor :terrain
    attr_accessor :content
    attr_reader :flipped, :id

    # "12: Lighthouse / Foresters Lodge", for choosing a board.
    def self.label(id)
      "#{id}: #{SECTIONS.fetch(id)[:location_hexes].map { |h| h[:k].titleize }.uniq.join(" / ")}"
    end

    def initialize(id, flipped)
      data = SECTIONS[id] || raise(ArgumentError, "Unknown board id: #{id}")
      @id = id
      @flipped = flipped
      @kind_overrides = {}
      @raw_silver_hexes = data[:silver_hexes]
      @raw_location_hexes = data[:location_hexes]
      map_data = @flipped == 0 ? data[:map] : data[:map].reverse.map(&:reverse)
      @terrain = Array.new(10) { Array.new(10) }
      map_data.each_with_index do |line, r|
        10.times { |c| @terrain[r][c] = line[c] }
      end
    end

    def terrain_at(row, column)
      @terrain[row][column]
    end

    def silver_hexes
      flip_hexes(@raw_silver_hexes).map do |h|
        kind = @kind_overrides[[ h[:r], h[:c] ]]
        kind ? h.merge(k: kind) : h
      end
    end

    # Capitol decree: the silver hex at section [row, col] becomes another kind (Castle -> Capitol).
    def change_silver_hex(row, col, kind)
      @kind_overrides[[ row, col ]] = kind
    end

    def silver_hex_kind(row, col)
      silver_hexes.find { |h| h[:r] == row && h[:c] == col }&.dig(:k)
    end

    def silver_hex_css_class(row, col)
      SILVER_HEX_KINDS.dig(silver_hex_kind(row, col), :css_class)
    end

    def silver_hex_description(row, col)
      SILVER_HEX_KINDS.dig(silver_hex_kind(row, col), :description)
    end

    def location_hexes
      flip_hexes(@raw_location_hexes)
    end

    private

    def flip_hexes(hexes)
      return hexes if @flipped == 0
      hexes.map { |h| h.merge(r: 9 - h[:r], c: 9 - h[:c]) }
    end
  end
end
