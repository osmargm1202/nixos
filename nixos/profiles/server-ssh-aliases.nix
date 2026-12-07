{
  programs.ssh.extraConfig = ''
    Host lenovo-server
      HostName lenovo
      User osmarg

    Host orgm-server
      HostName server.or-gm.com
      User osmarg

    Host slci-server
      HostName slci
      User osmarg

    Host *
  '';
}
