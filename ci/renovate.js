// Our own Renovate's settings. The pipeline (ci/Jenkinsfile) runs it on the homelab, for this repository and the
// planner's image only. renovate.json is for the hosted Renovate and keeps it off; ours ignores that file.
module.exports = {
  platform: 'github',
  repositories: ['dafywinf-homelab-platform/household-planner-deploy'],
  requireConfig: 'ignored',
  onboarding: false,
  // RENOVATE_TOKEN is read from the environment
  hostRules: [{ matchHost: 'ghcr.io', hostType: 'docker', username: 'dafywinf', password: process.env.IMAGE_TOKEN }],

  enabledManagers: ['helm-values'],
  'helm-values': { managerFilePatterns: ['/^environments/sit\\.yaml$/'] },
  // Not renovate/: the hosted one tidies away branches with that name in a repository where it is off
  branchPrefix: 'sit/',
  dependencyDashboard: { enabled: false },
  separateMajorMinor: false,
  prHourlyLimit: 0,
  prConcurrentLimit: 0,

  // This repository is public and the planner's is not
  fetchChangeLogs: 'off',
  prBodyTemplate: '{{{table}}}\n\nOpened by the `household-planner/sit/deploy` job in Jenkins. It merges itself once `validate` passes.',

  packageRules: [
    { description: 'Only new versions: a published one never changes', matchUpdateTypes: ['digest', 'pin', 'pinDigest'], enabled: false },
    {
      matchPackageNames: ['ghcr.io/dafywinf/household-planner'],
      matchUpdateTypes: ['major', 'minor', 'patch'],
      pinDigests: true,
      branchTopic: 'household-planner',
      // "feat: planner 0.1.7". ci/common.sh finds the pull request by the end of that title
      commitMessagePrefix: 'feat:',
      commitMessageAction: '',
      commitMessageTopic: 'planner',
      commitMessageExtra: '{{{newVersion}}}',
      automerge: true,
      platformAutomerge: true,
      automergeStrategy: 'squash',
    },
  ],
};
