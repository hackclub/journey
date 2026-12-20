#!/usr/bin/env ruby
# frozen_string_literal: true

# The runtime image has no shell. jemalloc is applied to the process we exec,
# which is the same moment the old bash entrypoint exported LD_PRELOAD.
unless ENV.key?("LD_PRELOAD")
  lib = Dir["/usr/lib/*/libjemalloc.so.2"].first
  ENV["LD_PRELOAD"] = lib if lib
end

if ARGV[-2] == "./bin/rails" && ARGV[-1] == "server"
  system("./bin/rails", "db:prepare") || abort("db:prepare failed")
  spawn("./bin/rails", "solid_queue:start")
end

exec(*ARGV)
