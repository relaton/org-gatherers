# The gatherers of the organizational register of relaton
#
# Each gatherer reads what one standards body publishes -- the register it
# serves, the pages that state its structure -- and writes one unit record
# per unit it holds, the records the converters of the relaton gem turn into
# the profile documents the register serves. The gatherer carries the
# reading: the fetching, the session handling, the shapes of the pages. It
# carries no research and no invention: it states what the body publishes,
# and it stamps the source of every fact it writes.
module Relaton
  module Org
    module Gatherers
      autoload :Iso, "relaton/org/gatherers/iso"
      autoload :Ietf, "relaton/org/gatherers/ietf"
      autoload :Itu, "relaton/org/gatherers/itu"
      autoload :ThreeGpp, "relaton/org/gatherers/three_gpp"
      autoload :Ogc, "relaton/org/gatherers/ogc"
      autoload :Iec, "relaton/org/gatherers/iec"
      autoload :W3c, "relaton/org/gatherers/w3c"
      autoload :Etsi, "relaton/org/gatherers/etsi"
      autoload :Oasis, "relaton/org/gatherers/oasis"
      autoload :Cen, "relaton/org/gatherers/cen"
      autoload :Astm, "relaton/org/gatherers/astm"
      autoload :Ieee, "relaton/org/gatherers/ieee"
      autoload :Ecss, "relaton/org/gatherers/ecss"
      autoload :Un, "relaton/org/gatherers/un"
      autoload :SnapshotRule, "relaton/org/gatherers/snapshot_rule"
      autoload :Provenance, "relaton/org/gatherers/provenance"
    end
  end
end
