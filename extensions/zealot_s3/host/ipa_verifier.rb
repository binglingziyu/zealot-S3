# frozen_string_literal: true

# macOS launchd worker. Never load code or configuration from the queue.
require 'timeout'
require 'find'
require 'fileutils'

ROOT = File.realpath(ARGV.fetch(0))
File.umask(0o077)

def verify(bundle)
  return 'invalid' unless File.directory?(bundle)
  Find.find(bundle) do |file|
    stat = File.lstat(file)
    return 'invalid' unless stat.directory? || stat.file?
  end
  pid = Process.spawn('/usr/bin/codesign', '--verify', '--strict', '--deep', '--all-architectures',
                      '-R=anchor apple generic', bundle, in: File::NULL, out: File::NULL, err: File::NULL)
  status = Timeout.timeout(55) { Process.wait2(pid).last }
  return 'unavailable' unless status.exited?
  status.success? ? 'valid' : 'invalid'
rescue Timeout::Error
  Process.kill('KILL', pid) rescue nil
  Process.wait(pid) rescue nil
  'unavailable'
end

def process_request(dir)
  return if File.symlink?(dir) || !File.directory?(dir)
  # The parser can be terminated by its CPU or wall-clock limit.
  if File.mtime(dir) < Time.now - 7200
    FileUtils.remove_entry_secure(dir)
    return
  end
  return unless File.file?(File.join(dir, 'ready'))
  return if %w[valid invalid unavailable].any? { |name| File.exist?(File.join(dir, name)) }
  result = verify(File.join(dir, 'Bundle.app'))
  File.open(File.join(dir, result), 'wx') { |file| file.write('') }
rescue Errno::ENOENT, Errno::EEXIST
  # Request removed by the client on completion or timeout.
rescue StandardError => e
  warn "IPA verifier: #{e.class}"
end

loop do
  Dir.children(ROOT).grep(/\Aipa-[a-zA-Z0-9-]+\z/).each { |name| process_request(File.join(ROOT, name)) }
  sleep 0.4
end
