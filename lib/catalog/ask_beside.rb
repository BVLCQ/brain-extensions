# Run inside Brain itself by brain.rb: ruby ask_beside.rb <Brain's files> <folder of what it needs> <the package's folder>. It loads the first
# ones as a start of Brain does, asks what `brain extensions validate` asks of the last, and writes the answer in its home.
source, needs, folder = ARGV
home = Dir.home
ENV.update("RAILS_ENV" => "production", "BRAIN_CORE_ONLY" => "1", "BRAIN_DATA_DIR" => File.join(home, "data"), "BOOTSNAP_CACHE_DIR" => File.join(home, "cache"), "SECRET_KEY_BASE" => "x" * 64)
require File.join(source, "config/environment")

declarative = Brain::Extensions::Declarative
declarative::Loader.new(Brain::Extensions.registry, needs).load
verdict = declarative::Check.call(folder)
File.write(File.join(home, "answer"), JSON.generate("refusal" => verdict.refusal, "missing" => verdict.missing))
