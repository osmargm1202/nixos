#!/usr/bin/env python3
"""Stock Goodix, scoped GDM/Polkit fingerprint PAM and password-only sudo."""
import json
from pathlib import Path
import subprocess
import sys

root=Path(__file__).resolve().parents[1]
flake=sys.argv[1] if len(sys.argv)>1 else str(root)
projection=r'''s: let
 c=s.config; r=c.specialisation.server.configuration; lib=s.pkgs.lib;
 view=x: {
   enabled=x.services.fprintd.enable;
   tod=x.services.fprintd.tod.enable;
   package=toString x.services.fprintd.package;
   generic=builtins.mapAttrs (_: p: p.fprintAuth) x.security.pam.services;
   pam=builtins.mapAttrs (_: p: p.text) x.security.pam.services;
   gdm=x.services.displayManager.gdm.enable;
   sddm=x.services.displayManager.sddm.enable;
   qylock=x.orgm.sway.fingerprint.enable;
   wheelNeedsPassword=x.security.sudo.wheelNeedsPassword;
 };
in {normal=view c; server=view r; stock=toString s.pkgs.fprintd;
  libfprint=s.pkgs.libfprint.version;
  assertions=map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
}'''
r=subprocess.run(['nix','eval','--impure','--json',f'path:{flake}#nixosConfigurations.x13','--apply',projection],text=True,capture_output=True)
assert r.returncode==0,r.stderr
c=json.loads(r.stdout)
assert not c['assertions']
normal,server=c['normal'],c['server']
assert normal['enabled'] and normal['gdm'] and normal['qylock'] and not normal['sddm'] and not normal['tod']
assert normal['package']==c['stock']
assert {name for name,enabled in normal['generic'].items() if enabled}=={'polkit-1'},normal['generic']
assert normal['wheelNeedsPassword']
readers=[name for name,text in normal['pam'].items() if 'pam_fprintd.so' in text]
assert readers==['gdm-fingerprint','polkit-1'],readers
for name in ['sudo','polkit-1','login']:
 assert 'pam_unix.so' in normal['pam'][name], 'password fallback required'
assert 'required' in normal['pam']['gdm-fingerprint']
for name in ['sudo','su','sshd','login']:
 assert name in normal['pam'] and 'pam_fprintd.so' not in normal['pam'][name]
assert not any(server[name] for name in ['enabled', 'gdm', 'sddm', 'tod', 'qylock'])
assert not any(server['generic'].values())
assert not any('pam_fprintd.so' in text for text in server['pam'].values())
print('PASS: stock Goodix, GDM/Qylock/Polkit fingerprint, password-only sudo/SSH/console and headless Server')
print('Selected libfprint:',c['libfprint'])
