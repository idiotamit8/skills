#!/usr/bin/env node
// Symlinks every <name>/SKILL.md folder in this repo into ~/.claude/skills/.
// Run via: npx github:idiotamit8/skills
// (Alternative: `npx skills add idiotamit8/skills` — the shared vercel-labs/skills
// CLI, which also works for non-Claude agents and supports list/update/remove.)

const fs = require("fs");
const path = require("path");
const os = require("os");

const repoRoot = path.resolve(__dirname, "..");
const claudeSkillsDir = path.join(os.homedir(), ".claude", "skills");

fs.mkdirSync(claudeSkillsDir, { recursive: true });

const skillNames = fs
  .readdirSync(repoRoot, { withFileTypes: true })
  .filter((e) => e.isDirectory())
  .map((e) => e.name)
  .filter((name) => fs.existsSync(path.join(repoRoot, name, "SKILL.md")));

if (skillNames.length === 0) {
  console.error("No skills found (no <name>/SKILL.md folders in this repo).");
  process.exit(1);
}

for (const name of skillNames) {
  const src = path.join(repoRoot, name);
  const dest = path.join(claudeSkillsDir, name);

  let existing = null;
  try {
    existing = fs.lstatSync(dest);
  } catch (_) {
    // doesn't exist yet
  }

  if (existing) {
    if (existing.isSymbolicLink() && fs.realpathSync(dest) === fs.realpathSync(src)) {
      console.log(`already installed: ${name} -> ${dest}`);
      continue;
    }
    const backup = `${dest}.bak-${Date.now()}`;
    fs.renameSync(dest, backup);
    console.log(`moved existing ${dest} -> ${backup}`);
  }

  try {
    fs.symlinkSync(src, dest, "dir");
    console.log(`installed: ${name} -> ${dest}`);
  } catch (err) {
    console.error(`failed to install ${name}: ${err.message}`);
  }
}

console.log("\nDone. Start a new Claude Code session to pick up the installed skill(s).");

console.log("\nSuggested additional skills (other people's repos — review before installing):");
console.log("  npx skills add mattpocock/skills                  # Matt Pocock — general TS/engineering skill pack");
console.log("  npx skills add thananon/9arm-skills                # thananon — engineering + productivity skills");
console.log("  npx skills add multica-ai/andrej-karpathy-skills   # CLAUDE.md behavior guide from Karpathy's LLM-coding-pitfalls notes");
