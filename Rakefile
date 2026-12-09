# frozen_string_literal: true

require "rspec/core/rake_task"

Dir.glob(File.join(__dir__, "lib", "relaton", "org", "gatherers", "*.rb")).sort.each do |f|
  load f
end

desc "Run the gatherers' spec suite"
RSpec::Core::RakeTask.new(:spec)

task default: :spec
