# The old flake selector remains an alias for this host.
source "${BASH_SOURCE[0]%/*}/host-orgm.bash"

alias os='orgm-nh switch'
alias osboot='orgm-nh boot'

oss() {
  orgm-nh switch "$@"
}

ossu() {
  orgm-nh switch --update "$@"
}
