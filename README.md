# HIPAA-Aligned Hub and Spoke Network on Azure

A segmented Azure network for a healthcare setting, built with Terraform. Clinical and analytics systems sit on separate networks, a central firewall controls traffic between them and out to the internet, administrators sign in privately, and refused requests are logged.

**Video walkthrough:** [Terraform HIPAA Hub and Spoke Azure Network (Loom)](https://www.loom.com/share/91026117218f47b28dc4e8413374fb1a)

## The Business Problem This Lab Solves

On a flat network, any computer can try to reach any other. One phished employee or infected machine can become a path toward patient records, and without logs nobody can say what was attempted. Healthcare organizations also have to show how they control access to electronic patient data, not just say that they do.

This lab separates the systems, sends their traffic through one checkpoint, and records what that checkpoint decides.

## How This Lab Solves It

| Business challenge | Solution in this lab | Proof |
|---|---|---|
| A compromised clinical machine could reach other systems | Separate networks, with a firewall rule that denies spoke-to-spoke traffic | [Port 22 from spoke 1 to spoke 2 was blocked](screenshots/05-spoke1-to-spoke2-blocked.png) and [the firewall log names the rule](screenshots/10-firewall-network-log.png) |
| Servers could send data anywhere on the internet | Outbound traffic limited to approved sites over HTTPS | [Approved site returned 200](screenshots/07-approved-site-200.png), [example.com failed](screenshots/08-other-site-refused.png), [both decisions logged](screenshots/11-firewall-application-log.png) |
| Servers exposed to the internet get attacked | No public IP on either virtual machine; sign-in through Azure Bastion | [Both machines show no public IP](screenshots/04-vms-no-public-ip.png) |
| Secrets could be read from anywhere | Key Vault with its network closed by default | [My own laptop was refused](screenshots/02-key-vault-refused.png) |
| Nobody can say who tried what | Firewall and Key Vault logs in one Log Analytics workspace | [Refused vault requests logged as 403](screenshots/03-key-vault-log.png) |

## Architecture

![Hub and spoke architecture: a hub network with Azure Firewall and Bastion between a clinical spoke and an analytics spoke](screenshots/00-architecture.png)

| Network | Address range | Purpose |
|---|---|---|
| Hub | `10.0.0.0/16` | Azure Firewall, Azure Bastion, shared services |
| Spoke 1 | `10.1.0.0/16` | Clinical workloads |
| Spoke 2 | `10.2.0.0/16` | Analytics workloads |

The spokes connect to the hub but not to each other. Network security groups on each spoke subnet add a second layer behind the firewall.

### Adding Another Spoke

The hub makes growth easier because the firewall, Bastion and log workspace are already in place. A new clinic or department needs:

1. A new spoke network with its own address range, subnets and security groups
2. Peering between that spoke and the hub
3. A route table that sends its traffic to the firewall
4. Its address range added to the approved-sites rule, if it needs outbound access
5. A flow log, so its traffic is recorded

Traffic the firewall has no allow rule for is denied by default, so a new spoke starts closed and is opened only where needed. This lab was built and tested with two spokes.

## How It Relates to HIPAA

These controls support parts of the [HIPAA Security Rule technical safeguards, 45 CFR 164.312](https://www.ecfr.gov/current/title-45/subtitle-A/subchapter-C/part-164/subpart-C/section-164.312).

| Safeguard | What supports it here | Status |
|---|---|---|
| Access control, 164.312(a) | Network separation, closed Key Vault, private sign-in, Key Vault roles | Network block and vault refusal tested; sign-in used during the lab; roles assigned, not tested separately |
| Audit controls, 164.312(b) | Firewall and Key Vault logs in Log Analytics; VNet flow logs | Firewall and vault logs checked; flow logs turned on, data not reviewed |
| Transmission security, 164.312(e) | Outbound HTTPS to approved sites; TLS 1.2 minimum on log storage | Outbound rule tested; TLS setting in place |

**This is HIPAA-aligned, not HIPAA-compliant or certified.** The lab holds no patient data. Compliance also depends on work outside the network, such as a risk analysis, written policies, staff training and vendor agreements ([HHS summary](https://www.hhs.gov/hipaa/for-professionals/security/laws-regulations/index.html)).

## Build Walkthrough

### 1. Deploy the low-cost network

Terraform creates 35 items first: the three networks, subnets, security groups, peering, Key Vault, Log Analytics, storage, flow logs and a report-only policy assignment. The hourly services stay off.

```powershell
copy terraform.tfvars.example terraform.tfvars   # then edit the values
terraform init
terraform plan
terraform apply
```

Both hub connections show `Connected`:

![Peering from the hub to both spokes shows Connected](screenshots/01-peering-connected.png)

### 2. Check that Key Vault is closed

Listing secrets from my laptop failed with `ForbiddenByFirewall`, even though my account administers the vault. The network rule refused the request.

![Key Vault refuses the request with ForbiddenByFirewall](screenshots/02-key-vault-refused.png)

The vault's audit log records refused requests as `403`. The ones shown are `CertificateContactsGet` calls, most likely from Terraform reading the vault each time it ran from the same laptop:

![Key Vault audit log with 403 entries](screenshots/03-key-vault-log.png)

### 3. Turn on the firewall session

The firewall, Bastion, routes and two test machines are 17 more items that exist only while `session_on` is true, because most of the cost is billed by the hour. The command below builds them all at once. My own build went in stages because of the errors listed under Troubleshooting.

```powershell
terraform apply -var "session_on=true"
```

Both machines run with no public IP address:

![Both virtual machines running with no public IP](screenshots/04-vms-no-public-ip.png)

Internet traffic and traffic to spoke 2 are both routed to the firewall at `10.0.1.4`:

![Route table with the firewall as next hop](screenshots/09-route-table.png)

### 4. Test isolation between the spokes

First I confirmed from inside spoke 2 that the service was running:

![Port 22 is open from inside spoke 2](screenshots/06-spoke2-service-open.png)

The same check from spoke 1 was blocked:

![Port 22 on spoke 2 is blocked from spoke 1](screenshots/05-spoke1-to-spoke2-blocked.png)

The firewall log shows the attempts denied by `deny-spoke1-to-spoke2`:

![Firewall network log showing Deny entries](screenshots/10-firewall-network-log.png)

### 5. Test outbound control

The approved site returned `200`:

![packages.microsoft.com returns 200](screenshots/07-approved-site-200.png)

A site that isn't approved failed:

![example.com fails](screenshots/08-other-site-refused.png)

The log shows one allow and the rest denied. The blank **Rule** value means no rule allowed the site, so the firewall denied it by default. It also caught both machines trying to reach `changelogs.ubuntu.com` on their own.

![Firewall application log](screenshots/11-firewall-application-log.png)

## Troubleshooting

| Issue | Cause | Fix |
|---|---|---|
| One flow log failed with `InternalServerError` while an identical one succeeded | Most likely an Azure-side error, since both used the same settings | Deleted the failed copy, applied again and confirmed both succeeded |
| `SkuNotAvailable` for the first VM size | No capacity for that size in East US 2 | Moved to a different VM family |
| Quota error on the next VM size | My limit for that family was 0 | Checked quotas and used `Standard_D2s_v6`, with accelerated networking on |
| Firewall failed with `InternalServerError`, then the rules failed with `FirewallPolicyUpdateFailed` | The rules were updating while the firewall was in a failed state | Deleted the failed firewall, added `depends_on` so the rules finish first, waited, and applied again |
| `cost_switch` output said OFF while the firewall was running | A `-target` apply didn't refresh that output | Ran a full apply |

Capacity and quota look alike but are different problems: capacity is what Azure has available in a region, and quota is what my subscription may use.

## What Was Tested and What Wasn't

**Tested:** spoke 1 to spoke 2 blocked, approved and unapproved outbound sites, routes to the firewall, no public IPs on the machines, Key Vault refusing my laptop, and the firewall and vault logs.

**Built but not tested on its own:** the network security group rules (the firewall blocked the traffic first), the spoke 2 to spoke 1 firewall rule, the flow log data, and the results of the report-only HITRUST/HIPAA policy.

## Skills Demonstrated

- **Network security:** hub and spoke design, Azure Firewall rules, network security groups, forced routing
- **Access control:** Azure Bastion, private-only machines, Key Vault network rules and RBAC
- **Logging and evidence:** diagnostic settings, Log Analytics, KQL queries
- **Infrastructure as code:** Terraform variables, conditional resources, dependencies
- **Cost control:** a single switch for the services that bill by the hour
- **Troubleshooting:** capacity, quota, platform errors and deployment order

## Files

| File | Purpose |
|---|---|
| `providers.tf`, `variables.tf`, `outputs.tf` | Setup, inputs and results |
| `hub.tf` | Hub network, Key Vault, Log Analytics, storage |
| `spokes.tf` | Both spokes, security groups, peering |
| `monitoring.tf` | Key Vault logging, flow logs, report-only policy assignment |
| `firewall.tf` | Firewall, rules, routes, Bastion, test machines |

`terraform.tfvars` and state files are git-ignored because they can contain passwords.

## Cleanup

Turn off the hourly services and keep the low-cost network:

```powershell
terraform apply -var "session_on=false"
```

Remove everything:

```powershell
terraform destroy
```

## Follow-up Labs

- Reach Key Vault and storage through private endpoints
- Replace the shared test login with named accounts and multi-factor authentication
- Turn on Key Vault purge protection and set log retention from a written policy
- Review the results of the HITRUST/HIPAA policy assignment
- Alert on repeated denied traffic
