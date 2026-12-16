require 'fileutils'
require 'tmpdir'
require 'tempfile'
require 'digest'

# Cooperative filesystem mutation boundary. A user-wide lock deliberately also
# covers overlapping workspace grants, directory operations and multi-file
# patches. No lock is held by shell commands or external writers. The lock file
# is never removed (unlinking it would allow two independent lock identities).
module AgentSuiteFileMutation
  module_function

  def synchronize
    dir = File.join(Dir.tmpdir, "scout-workspace-mutation-#{Process.uid}")
    begin
      Dir.mkdir(dir, 0700)
    rescue Errno::EEXIST
    end
    stat = File.lstat(dir)
    unless stat.directory? && stat.uid == Process.uid && (stat.mode & 0077).zero?
      raise IOError, 'Unsafe Workspace mutation lock directory'
    end
    flags = File::RDWR | File::CREAT | File::NOFOLLOW
    File.open(File.join(dir, 'lock'), flags, 0600) do |lock|
      stat = lock.stat
      unless stat.file? && stat.uid == Process.uid && stat.nlink == 1 && (stat.mode & 0077).zero?
        raise IOError, 'Unsafe Workspace mutation lock file'
      end
      raise IOError, 'Could not acquire Workspace mutation lock' unless lock.flock(File::LOCK_EX)
      yield
    end
  end

  # For an existing plain file preserve permissions and the symlink itself.
  # Refuse hard-linked files: replacing a directory entry would split aliases.
  # Caller must authorize the original path and hold the mutation lock.
  def replace_file(path, content)
    target = File.realpath(path)
    stat = File.stat(target)
    raise IOError, "Not a regular file: #{path}" unless stat.file?
    raise IOError, "Cannot atomically replace a hard-linked file: #{path}" unless stat.nlink == 1
    raise IOError, "File is not writable: #{path}" unless File.writable?(target) && (stat.mode & 0222) != 0
    raise IOError, "Cannot preserve ownership of #{path}" unless stat.uid == Process.euid
    Tempfile.create(['.workspace-edit-', '.tmp'], File.dirname(target)) do |tmp|
      tmp.binmode
      tmp.write(content)
      tmp.flush
      File.chown(-1, stat.gid, tmp.path) if tmp.stat.gid != stat.gid
      File.chmod(stat.mode & 0777, tmp.path)
      File.rename(tmp.path, target)
    end
  end

  # Create a new ordinary file atomically. Never replace a dangling link.
  def create_file(path, content)
    raise IOError, "Target already exists: #{path}" if File.exist?(path) || File.symlink?(path)
    FileUtils.mkdir_p(File.dirname(path))
    Tempfile.create(['.workspace-write-', '.tmp'], File.dirname(path)) do |tmp|
      tmp.binmode
      tmp.write(content)
      tmp.flush
      File.chmod(0666 & ~File.umask, tmp.path)
      File.rename(tmp.path, path)
    end
  end

  # Distinguish missing, empty, symlink, and regular file; do not read FIFOs.
  def fingerprint(path)
    stat = File.lstat(path)
    return [:symlink, File.readlink(path), File.file?(path) ? Digest::SHA256.file(path).hexdigest : nil] if stat.symlink?
    return [:file, Digest::SHA256.file(path).hexdigest, stat.mode & 07777] if stat.file?
    [:other, stat.ftype]
  rescue Errno::ENOENT, Errno::ENOTDIR
    [:absent]
  rescue SystemCallError => e
    [:unavailable, e.class.name]
  end
end
