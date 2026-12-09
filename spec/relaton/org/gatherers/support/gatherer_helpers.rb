# frozen_string_literal: true

require "date"
require "tmpdir"

# Helpers shared by the specs of the unit gatherers, included in every example
# group of this suite. They are never top-level methods: a top-level `def` in
# a spec file becomes a private method of Object for the whole process, so two
# spec files that define the same name with different signatures collide when
# the suite runs in one process. A helper only one gatherer's spec needs is
# defined inside that spec's `describe` block.
module Relaton
  module Org
    module GathererSpecHelpers
      def feed(path)
        File.read(path, encoding: "UTF-8")
      end

      def unit_of(units, notation)
        units.find do |unit|
          unit.identifiers.any? { |identifier| identifier.notation == notation }
        end
      end

      def statuses_of(unit)
        unit.status.map(&:status)
      end

      # The fixture the gatherers' specs read, by the name the suite states it
      # under: the file as committed, with the date a fixture was fetched at
      # replaced by today's where the fixture anchors it, so the suite reads
      # the fixture as fresh
      def read_fixture(file)
        File.read("fixtures/#{file}", encoding: "UTF-8")
          .gsub(%r{(?<=<fetched>)\d{4}-\d{2}-\d{2}(?=</fetched>)},
                Date.today.to_s)
      end

      # Writes the records given as one YAML file per unit into a directory
      # that lasts for the block, the layout the register holds
      def in_register_dir(records)
        Dir.mktmpdir("relaton-org-index") do |dir|
          records.each do |name, yaml|
            File.write(File.join(dir, "#{name}.yaml"), yaml)
          end
          yield dir
        end
      end
    end
  end
end

RSpec.configure do |config|
  config.include Relaton::Org::GathererSpecHelpers
end
