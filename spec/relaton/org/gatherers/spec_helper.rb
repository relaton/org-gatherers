# frozen_string_literal: true

require "bundler/setup"

# The gatherers under test: the load path the gatherers' autoloads resolve
# through, since this repository ships no gemspec of its own
$LOAD_PATH.unshift(File.expand_path("../../../../lib", __dir__))

require "relaton/org"
require "relaton/org/gatherers"

Dir[File.join(__dir__, "support", "*.rb")].each { |f| require f }
