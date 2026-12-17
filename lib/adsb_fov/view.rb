# frozen_string_literal: true

module AdsbFov
  # What a camera sees at an observer: the Position of a Track at a time, and
  # a cone around the field of view.
  #
  # The camera is any object with these methods, e.g. a SatFov::Camera:
  #
  #   camera.sky_to_pixel(az, el)  # => [x, y], or nil off the image
  #   camera.pixel_to_sky(x, y)    # => [az, el], or nil off the lens model
  #   camera.image_size            # => [width, height]
  #
  # Directions are the azimuth and the apparent elevation [deg]. Pixels
  # follow OpenCV: integer values at the centers of the pixels.
  class View
    # Points on each side of the image for the cone, and what is added to it
    # for the image between them and the refraction [deg].
    POINTS = 48
    MARGIN_DEG = 1.0

    attr_reader :observer, :camera

    # Unit vector toward the center of the image, and the angle from it
    # within which the whole image is [deg].
    attr_reader :center, :radius_deg

    # The lowest elevation of the image [deg].
    attr_reader :lowest_deg

    def initialize(observer:, camera:)
      @observer = observer
      @camera = camera
      width, height = camera.image_size
      @center = toward((width - 1) / 2.0, (height - 1) / 2.0) or
        raise ArgumentError, "the center of the image is outside the lens model"
      @edge = edge(width, height).freeze
      @radius_deg = @edge.map { |vertex| Vector3.angle(@center, vertex) }.max + MARGIN_DEG
      @lowest_deg = Math.asin(@edge.map(&:last).min.clamp(-1.0, 1.0)) * RAD2DEG
      freeze
    end

    # The Position of +track+ at +time+, or nil where the track has none.
    def position(track, time)
      state = track.at(time) or return
      direction = observer.direction(state.position, state.velocity)
      el_deg = direction.el_deg + Refraction.angle(direction.el_deg, state.altitude_m - observer.height_m)
      Position.new(time:, aircraft: track.aircraft, pixel: camera.sky_to_pixel(direction.az_deg, el_deg),
                   error_deg: Uncertainty.angle(state, direction), **direction.to_h, el_deg:,
                   **state.to_h.except(:time, :position, :velocity))
    end

    # The angle of a Position from the cone around the image [deg], 0 in it.
    def angle_off(position) = [Vector3.angle(center, position.unit_vector) - radius_deg, 0.0].max

    # Whether a Direction is on the image or not farther than +angle+ [deg]
    # from its edge (or MARGIN_DEG more).
    def near?(direction, angle)
      return true if camera.sky_to_pixel(direction.az_deg, direction.el_deg)

      vector = direction.unit_vector
      angle += MARGIN_DEG
      return false if Vector3.angle(center, vector) > radius_deg + angle

      @edge.any? { |vertex| Vector3.angle(vertex, vector) <= angle }
    end

    private

    def toward(x, y) = camera.pixel_to_sky(x, y)&.then { |az, el| Vector3.from_az_el(az, el) }

    # The directions around the edge of the image that the lens model has.
    def edge(width, height)
      corners = [[-0.5, -0.5], [width - 0.5, -0.5], [width - 0.5, height - 0.5], [-0.5, height - 0.5]]
      corners.zip(corners.rotate).flat_map do |(x0, y0), (x1, y1)|
        Array.new(POINTS) { |i| toward(x0 + (x1 - x0) * i / POINTS, y0 + (y1 - y0) * i / POINTS) }
      end.compact
    end
  end
end
