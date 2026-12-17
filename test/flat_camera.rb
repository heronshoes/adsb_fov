# frozen_string_literal: true

# A camera whose pixels go evenly with the azimuth and the elevation.
FlatCamera = Data.define(:az, :el, :pixels_per_deg, :image_size) do
  def initialize(az: 0.0, el: 40.0, pixels_per_deg: 20.0, image_size: [1200, 800]) = super

  def sky_to_pixel(azimuth, elevation)
    width, height = image_size
    x = (width - 1) / 2.0 + ((azimuth - az + 180) % 360 - 180) * pixels_per_deg
    y = (height - 1) / 2.0 - (elevation - el) * pixels_per_deg
    [x, y] if x.between?(-0.5, width - 0.5) && y.between?(-0.5, height - 0.5)
  end

  def pixel_to_sky(x, y)
    width, height = image_size
    [(az + (x - (width - 1) / 2.0) / pixels_per_deg) % 360, el - (y - (height - 1) / 2.0) / pixels_per_deg]
  end
end
