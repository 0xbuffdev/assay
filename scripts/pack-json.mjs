/**
 * Normalize `npm pack --json` output across supported npm majors.
 * npm 11 emits an array of tarball records; npm 12 emits an object keyed by
 * package name (merged `proc-log` buffers). Both must describe exactly one
 * tarball for `expectedName`.
 */
export function parseSinglePackResult(output, expectedName) {
  if (typeof expectedName !== "string" || expectedName.length === 0) {
    throw new Error("Expected package name must be a nonempty string");
  }
  let parsed;
  try {
    parsed = JSON.parse(output);
  } catch {
    throw new Error("npm pack --json did not return valid JSON");
  }

  let items;
  if (Array.isArray(parsed)) {
    items = parsed;
  } else if (parsed !== null && typeof parsed === "object") {
    const keys = Object.keys(parsed);
    if (keys.length !== 1 || keys[0] !== expectedName) {
      throw new Error("npm pack --json object keys must be exactly the expected package name");
    }
    items = [parsed[expectedName]];
  } else {
    throw new Error("npm pack --json must be an array or a package-keyed object");
  }

  if (items.length !== 1) {
    throw new Error("npm pack --json must describe exactly one package");
  }
  const item = items[0];
  if (item === null || typeof item !== "object" || Array.isArray(item)) {
    throw new Error("npm pack --json entry must be an object");
  }
  if (item.name !== expectedName) {
    throw new Error("npm pack --json entry name must match the expected package name");
  }
  if (typeof item.filename !== "string" || !Array.isArray(item.files)) {
    throw new Error("npm pack --json entry must include filename and files");
  }
  return item;
}
