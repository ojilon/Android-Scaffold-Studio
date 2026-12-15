import { readFileSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const repositoryRoot = resolve(dirname(fileURLToPath(import.meta.url)), '..');
const versionSource = readFileSync(resolve(repositoryRoot, 'src/core/version.odin'), 'utf8');
const versionMatch = versionSource.match(/ASSTUDIO_VERSION\s*::\s*"([^"]+)"/);
if (!versionMatch) {
  throw new Error('ASSTUDIO_VERSION was not found in src/core/version.odin');
}

const projectVersion = versionMatch[1];
const semverPattern = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)(?:-((?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*)(?:\.(?:0|[1-9]\d*|\d*[A-Za-z-][0-9A-Za-z-]*))*))?(?:\+([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?$/;
if (!semverPattern.test(projectVersion)) {
  throw new Error(`Studio version is not SemVer: ${projectVersion}`);
}

const browserPackage = JSON.parse(readFileSync(resolve(repositoryRoot, 'web/package.json'), 'utf8'));
if (browserPackage.version !== projectVersion) {
  throw new Error(`Version mismatch: CLI ${projectVersion}, web package ${browserPackage.version}`);
}

console.log(`Android Scaffold Studio ${projectVersion}: CLI and web package versions match.`);
