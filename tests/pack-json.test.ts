import { describe, expect, it } from "vitest";
import { parseSinglePackResult } from "../scripts/pack-json.mjs";

const name = "@0xbuff/assay";
const item = {
  id: `${name}@0.0.2`,
  name,
  version: "0.0.2",
  size: 76406,
  filename: "0xbuff-assay-0.0.2.tgz",
  files: [{ path: "package.json", size: 1887 }],
};

describe("parseSinglePackResult", () => {
  it("accepts the npm 11 array format and returns the single entry", () => {
    const parsed = parseSinglePackResult(JSON.stringify([item]), name);
    expect(parsed.name).toBe(name);
    expect(parsed.filename).toBe("0xbuff-assay-0.0.2.tgz");
    expect(parsed.files).toEqual(item.files);
  });

  it("accepts the npm 12 package-keyed object format and returns the single entry", () => {
    const parsed = parseSinglePackResult(JSON.stringify({ [name]: item }), name);
    expect(parsed.name).toBe(name);
    expect(parsed.filename).toBe("0xbuff-assay-0.0.2.tgz");
    expect(parsed.files).toEqual(item.files);
  });

  it("ignores formatting whitespace from either format", () => {
    expect(parseSinglePackResult(`\n  ${JSON.stringify([item], null, 2)}\n`, name).name).toBe(name);
    expect(
      parseSinglePackResult(`\n  ${JSON.stringify({ [name]: item }, null, 2)}\n`, name).name,
    ).toBe(name);
  });

  it("rejects empty or multi-entry arrays", () => {
    expect(() => parseSinglePackResult("[]", name)).toThrow(/exactly one package/);
    expect(() => parseSinglePackResult(JSON.stringify([item, item]), name)).toThrow(
      /exactly one package/,
    );
  });

  it("rejects empty, extra-keyed, or wrong-keyed objects", () => {
    expect(() => parseSinglePackResult("{}", name)).toThrow(/expected package name/);
    expect(() =>
      parseSinglePackResult(JSON.stringify({ [name]: item, extra: item }), name),
    ).toThrow(/expected package name/);
    expect(() =>
      parseSinglePackResult(
        JSON.stringify({ "@0xbuff/other": { ...item, name: "@0xbuff/other" } }),
        name,
      ),
    ).toThrow(/expected package name/);
  });

  it("rejects non-JSON, null, primitive, and nested-array payloads", () => {
    for (const output of ["", "not json", "{broken", "null", "42", '"pack"', "true", "[[{}]]"]) {
      expect(() => parseSinglePackResult(output, name)).toThrow();
    }
    for (const badEntry of [null, 42, "tarball", [item]]) {
      expect(() => parseSinglePackResult(JSON.stringify([badEntry]), name)).toThrow(
        /entry must be an object/,
      );
      expect(() => parseSinglePackResult(JSON.stringify({ [name]: badEntry }), name)).toThrow(
        /entry must be an object/,
      );
    }
  });

  it("rejects entries whose name disagrees with the expected package or object key", () => {
    const mismatched = { ...item, name: "@0xbuff/assay-other" };
    expect(() => parseSinglePackResult(JSON.stringify([mismatched]), name)).toThrow(
      /entry name must match/,
    );
    expect(() => parseSinglePackResult(JSON.stringify({ [name]: mismatched }), name)).toThrow(
      /entry name must match/,
    );
    const missingName: Record<string, unknown> = { ...item };
    delete missingName.name;
    expect(() => parseSinglePackResult(JSON.stringify({ [name]: missingName }), name)).toThrow(
      /entry name must match/,
    );
  });

  it("rejects entries without a usable filename or files list", () => {
    for (const incomplete of [
      { ...item, filename: undefined },
      { ...item, filename: 42 },
      { ...item, files: undefined },
      { ...item, files: {} },
    ]) {
      expect(() => parseSinglePackResult(JSON.stringify([incomplete]), name)).toThrow(
        /filename and files/,
      );
    }
  });

  it("rejects an empty or non-string expected package name", () => {
    expect(() => parseSinglePackResult(JSON.stringify([item]), "")).toThrow(/nonempty string/);
    expect(() =>
      parseSinglePackResult(JSON.stringify([item]), undefined as unknown as string),
    ).toThrow(/nonempty string/);
  });
});
