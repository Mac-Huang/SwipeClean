# Sample Fixtures

## Duplicate Clusters
- **Cluster A (Brightness drift, 5 images)**: Each asset is the same base image rendered with deterministic +/-5–10% exposure adjustments. Feature prints match while perceptual hashes remain <0.12 apart, ensuring the tier-one comparison groups them.
- **Cluster B (Rotation & crop, 4 images)**: Assets share the same subject but apply +/-3 deg rotation and a small centred crop. Feature prints stay within 0.12, but perceptual hashes widen to ~0.18 so the heuristic bump keeps them grouped.
- **Cluster C (Text overlays, 3 images)**: Meme template variants add different captions and inverted text colours. Feature prints diverge (>0.12) yet perceptual hashes remain below 0.18, validating the tier-two fallback and keeping them separate from non-meme photos.

All fixture identifiers sort lexicographically and their timestamps live within a single capture window so clustering is deterministic. See `SampleLibrary.json` for exact identifiers.
