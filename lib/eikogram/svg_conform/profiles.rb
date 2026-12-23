# frozen_string_literal: true

require_relative "profile"

module Eikogram
  module SvgConform
    # The profile registry. Profiles are BUILT per Ractor (context): the
    # requirement objects memoize while validating, and the YAML -> model
    # step (lutaml-model) is not yet Ractor-safe, so a shared frozen table is
    # not possible yet. Only the profile SOURCE is global read-only content.
    module Profiles
      # Per-Ractor profile cache. A class variable is state on the class
      # object and raises Ractor::IsolationError from a worker Ractor.
      # Ractor.current[] (Ruby 3.4+) is Ractor-local and shared by the
      # Ractor's fibers; Thread.current[] is the pre-3.4 fallback.
      def self.cache
        store = Ractor.current.respond_to?(:[]) ? Ractor.current : Thread.current
        store[:eikogram_svg_conform_profiles] ||= {}
      end

      # GLOBAL READ-ONLY: the shipped profile names, the same in every Ractor.
      # Listed once while the main Ractor loads this file, so a worker Ractor
      # only reads the frozen table — a Dir.glob inside a worker Ractor hangs
      # on Windows with Ruby 4.0.
      PROFILE_NAMES = Ractor.make_shareable(
        Dir.glob(File.join(Profile::PROFILES_DIR, "*.yml"))
          .map { |file| File.basename(file, ".yml").to_sym },
      )

      def self.get(profile_id)
        case profile_id
        when Symbol, String
          load_profile(profile_id.to_s)
        when Profile
          profile_id
        else
          raise ProfileError, "Invalid profile: #{profile_id}"
        end
      end

      def self.available_profiles
        return cache.keys.map(&:to_sym) if cache.any?

        PROFILE_NAMES
      end

      def self.load(profile_name)
        load_profile(profile_name.to_s)
      end

      def self.list
        available_profiles.map(&:to_s)
      end

      def self.clear_cache!
        cache.clear
      end

      def self.load_profile(profile_name)
        return cache[profile_name] if cache[profile_name]

        profile_file = File.join(Profile::PROFILES_DIR, "#{profile_name}.yml")

        unless File.exist?(profile_file)
          raise ProfileError,
                "Profile not found: #{profile_name} (expected: #{profile_file})"
        end

        begin
          profile = Profile.load_from_file(profile_file)
          cache[profile_name] = profile
          profile
          # rescue => e
          #   raise e
          #   raise ProfileError, "Failed to load profile #{profile_name}: #{e.message}"
        end
      end
    end
  end
end
