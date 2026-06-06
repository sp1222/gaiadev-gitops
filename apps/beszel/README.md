# Beszel

Node monitoring service.

## Setting up Beszel-Agents

Because the permanent universal token needs to be generated before the secret or agent's daemonset are applied, it is ideal to follow these steps

1. deploy resources 00 through 04 first
2. setup the universal token in Beszel as a permanent token
3. get the public key from the `Public Key` section where you add a system
  * note: this public key is the same for all systems
3. create the kubeseal secret with the universal token and key
4. deploy 05 and 06
