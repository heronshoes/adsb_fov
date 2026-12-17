# frozen_string_literal: true

require_relative "lib/adsb_fov/version"

Gem::Specification.new do |spec|
  spec.name = "adsb_fov"
  spec.version = AdsbFov::VERSION
  spec.authors = ["Hirokazu SUZUKI"]
  spec.email = ["heronshoes877@gmail.com"]

  spec.summary = "Find the aircraft in a fixed camera's field of view from ADS-B data."
  spec.description = <<~DESC
    AdsbFov finds the aircraft that pass through the field of view of a calibrated fixed
    camera from the open flight data of adsb.lol: their tracks on the image, callsigns,
    registrations and types.
  DESC
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2.0"
  spec.metadata["rubygems_mfa_required"] = "true"

  # Specify which files should be added to the gem when it is released.
  # The `git ls-files -z` loads the files in the RubyGem that have been added into git.
  gemspec = File.basename(__FILE__)
  spec.files = IO.popen(%w[git ls-files -z], chdir: __dir__, err: IO::NULL) do |ls|
    ls.readlines("\x0", chomp: true).reject do |f|
      (f == gemspec) ||
        f.start_with?(*%w[bin/ Gemfile .gitignore test/ tools/ .github/ .rubocop.yml])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]
end
