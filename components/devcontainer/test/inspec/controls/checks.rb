title "Checks for devcontainer image"

ansible_variant = input('ansible_variant', value: false)
go_variant = input('go_variant', value: false)

control 'devcontainer-01' do
  impact 1.0
  title 'Verify the image is suitable for use as a devcontainer'
  desc 'Ensure the image contains essential tools and configurations'

  should_exist = [
    '/usr/bin/curl',
    '/usr/bin/eza',
    '/usr/bin/fastfetch',
    '/usr/bin/ping',
    '/usr/bin/task',
    '/usr/bin/vim',
    '/usr/local/bin/git',
    '/home/vscode/.atuin/bin/atuin',
  ]
  should_exist.each do |binary|
    describe file(binary) do
      it { should exist }
      it { should be_executable }
    end
  end
end

control 'devcontainer-02' do
  impact 1.0
  title 'Verify the container is run as user vscode'
  desc 'Ensure the container is configured to run as the vscode user.'

  describe user('vscode') do
    it { should exist }
    its('uid') { should eq 1000 }
    its('home') { should eq '/home/vscode' }
  end
end

control 'devcontainer-03' do
  impact 1.0
  title 'Verify the ansible variant contains ansible-dev-tools'
  desc 'Ensure the optional ansible stage exposes the expected ansible tooling on PATH.'
  only_if('only runs for the ansible devcontainer variant') do
    ansible_variant
  end

  should_exist = [
    '/opt/venvs/ansible-dev-tools/bin/ansible',
    '/opt/venvs/ansible-dev-tools/bin/ansible-lint',
    '/opt/venvs/ansible-dev-tools/bin/ansible-navigator',
    '/opt/venvs/ansible-dev-tools/bin/molecule',
  ]
  should_exist.each do |binary|
    describe file(binary) do
      it { should exist }
      it { should be_executable }
    end
  end

  describe os_env('PATH').content do
    it { should match(%r{^/opt/venvs/ansible-dev-tools/bin:}) }
  end
end

control 'devcontainer-04' do
  impact 1.0
  title 'Verify the go variant contains the Go toolchain and editor tooling'
  desc 'Ensure the optional go stage exposes Go, gopls, dlv, and native build tooling.'
  only_if('only runs for the go devcontainer variant') do
    go_variant
  end

  should_exist = [
    '/usr/local/go/bin/go',
    '/usr/local/bin/gopls',
    '/usr/local/bin/dlv',
    '/usr/bin/gcc',
  ]
  should_exist.each do |binary|
    describe file(binary) do
      it { should exist }
      it { should be_executable }
    end
  end

  describe command('go version') do
    its('exit_status') { should eq 0 }
    its('stdout') { should match(/^go version go/) }
  end

  describe os_env('PATH').content do
    it { should match(%r{^/usr/local/go/bin:}) }
  end
end

control 'devcontainer-05' do
  impact 1.0
  title 'Verify processes started via sudo use umask 0022'
  desc 'The docker-in-docker feature starts containerd via sudo. With the hardened UMASK 027 from login.defs, unpacked image layers are not readable for containers running as a non-root user.'

  describe command('sudo sh -c umask') do
    its('stdout.strip') { should eq '0022' }
  end
end

control 'devcontainer-06' do
  impact 1.0
  title 'Verify gcx (Grafana Cloud CLI) is installed with shell completion and read-only Claude settings'
  desc 'Ensure gcx is on PATH, bash completion is installed, and the user-level Claude Code settings keep gcx read-only.'

  describe file('/usr/local/bin/gcx') do
    it { should exist }
    it { should be_executable }
  end

  describe command('gcx --version') do
    its('exit_status') { should eq 0 }
    its('stdout') { should match(/^gcx version \d+\.\d+\.\d+/) }
  end

  describe file('/usr/share/bash-completion/completions/gcx') do
    it { should exist }
    its('size') { should be > 0 }
  end

  describe os_env('GCX_TELEMETRY') do
    its('content') { should eq 'disabled' }
  end

  describe os_env('GCX_KEYCHAIN') do
    its('content') { should eq 'off' }
  end

  describe json('/home/vscode/.claude/settings.json') do
    its(%w(permissions deny)) { should include 'Bash(gcx assistant prompt *)' }
    its(%w(permissions deny)) { should include 'Bash(gcx assistant investigations create *)' }
    its(%w(permissions deny)) { should include 'Bash(gcx api *)' }
    its(%w(permissions allow)) { should include 'Bash(gcx assistant investigations get *)' }
    its(%w(permissions disableBypassPermissionsMode)) { should eq 'disable' }
  end

  describe file('/home/vscode/.claude/hooks/gcx-read-only.sh') do
    it { should exist }
    it { should be_executable }
  end

  describe command(%q(echo '{"tool_input":{"command":"gcx assistant investigations create --title x"}}' | /home/vscode/.claude/hooks/gcx-read-only.sh)) do
    its('exit_status') { should eq 2 }
  end

  describe command(%q(echo '{"tool_input":{"command":"gcx --context prod assistant prompt hello"}}' | /home/vscode/.claude/hooks/gcx-read-only.sh)) do
    its('exit_status') { should eq 2 }
  end

  describe command(%q(echo '{"tool_input":{"command":"gcx assistant investigations list -o json"}}' | /home/vscode/.claude/hooks/gcx-read-only.sh)) do
    its('exit_status') { should eq 0 }
  end
end

control 'devcontainer-07' do
  impact 1.0
  title 'Claude skills'
  desc 'Skill folders from the skills submodule are installed, other files of its root are not (.dockerignore)'

  %w(
    create-or-update-pull-request
    github-actions-troubleshoot
    grafana-cloud-read-only
    sonarcloud-for-this-project
    transcript-to-markdown
  ).each do |skill|
    describe file("/home/vscode/.claude/skills/#{skill}/SKILL.md") do
      it { should exist }
      its('owner') { should eq 'vscode' }
    end
  end

  describe command('find /home/vscode/.claude/skills -mindepth 1 -maxdepth 1 -not -type d') do
    its('stdout') { should eq '' }
  end
end
