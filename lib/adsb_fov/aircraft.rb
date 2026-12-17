# frozen_string_literal: true

module AdsbFov
  # What is known of an aircraft apart from its flight. All but +hex+ may be
  # nil: the aircraft is not always in the database of the source.
  #
  # hex          :: ICAO 24-bit address, 6 hex digits ("~" first if it is not one)
  # registration :: e.g. "JA887A"
  # type         :: ICAO type code, e.g. "B789"
  # description  :: long name of the type
  # operator     :: registered owner or operator
  # flags        :: array of :military, :interesting, :pia and :ladd (the
  #                 last two: the owner asked not to be shown)
  Aircraft = Data.define(:hex, :registration, :type, :description, :operator, :flags) do
    def initialize(hex:, registration: nil, type: nil, description: nil, operator: nil, flags: [])
      super(hex:, registration:, type:, description:, operator:, flags: flags.dup.freeze)
    end
  end
end
