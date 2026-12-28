module Catalog
  # The names an extension may have, and those that read as another's (R13).
  module Names
    SHAPE = /\A[a-z][a-z0-9_]{1,39}\z/

    # The official extensions, listed or still to come: a name of theirs is nobody else's, whatever the catalog's folder says.
    OFFICIAL = %w[ brain2_import focus git_repos google granola hindsight jira opportunities opportunity_drive processes reports slack ].freeze

    # What Brain keeps for itself: its own name, and its commands' and tools' areas.
    RESERVED = %w[ brain brain2 brain3 core official oficial bvlcq extension extensions extensao extensoes catalog catalogo
      actions commands decisions deliveries docs doors events forms health inbox memory notes people plan probes proposals questions review runs settings sources
      overview person planning portfolio project query read records search tasks timeline wins ].freeze

    # As `skeleton` leaves them: "official" and "oficial" have an i in the place of their l.
    OURS = /brain(?!storm)|officiai|oficiai|bvicq/

    module_function

    # `others` are the names the catalog already has, the removed ones included.
    def judge(name, others)
      Catalog.refuse "name: use 2 to 40 of a-z, 0-9 and _, starting with a letter" unless name.is_a?(String) && SHAPE.match?(name)
      Catalog.refuse "name: #{name} is an official extension's" if OFFICIAL.include?(name)
      Catalog.refuse "name: #{name} is reserved to Brain" if RESERVED.include?(name)

      posed = OFFICIAL.find { close?(name, it) } || (others - [ name ]).find { skeleton(name) == skeleton(it) }
      Catalog.refuse "name: #{name} reads like #{posed}, which exists already" if posed
      Catalog.refuse "name: #{name} says it is Brain's own" if skeleton(name).match?(OURS)
    end

    # An official's is kept further away: one letter changed, added, left out or swapped.
    def close?(name, official)
      a, b = skeleton(name), skeleton(official)
      a == b || distance_one?(a, b)
    end

    # What the eye reads: the marks go, and the letters that look alike are one.
    def skeleton(name) = name.delete("_").gsub("rn", "m").gsub("vv", "w").tr("01l5", "oiis")

    def distance_one?(a, b)
      return false if (a.length - b.length).abs > 1

      start = (0...[ a.length, b.length ].min).find { a[it] != b[it] } || [ a.length, b.length ].min
      a[start + 1..] == b[start + 1..] || a[start + 1..] == b[start..] || a[start..] == b[start + 1..] ||
        (a[start, 2] == b[start, 2].to_s.reverse && a[start + 2..] == b[start + 2..])
    end
  end
end
