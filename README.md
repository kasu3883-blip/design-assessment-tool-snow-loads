# design-assessment-tool-snow-loads
Katie Sullivan, December 2026, University of Colorado, Boulder CEAE Department. This code was created as part of an M.S. Report. The example followed in this starter code is ASCE 7-22 DG40 found in the Rain and Ponding Guide (Example 2). 

Two designs are run through the same routine and compared at the end:
1) Design 1: ASCE 7-22 ground snow load  (inputs: pg_ASCE, Ct_ASCE, W2_ASCE)
2) Design 2: LiDAR-derived ground snow load (inputs: pg_LiDAR, Ct_LiDAR, W2_LiDAR)
Each member is sized for the worst of: no drift / Case 1 (wind N-S) / Case 2 (wind E-W).

This tool was created to assess the cost and design comparisons between the structural design of a building to withstand an ASCE-derived roof snow load and a LiDAR-extracted (or remotely-sensed) roof snow load. 

The input parameters are as follows:
1) the ground snow load for ASCE (based on location and risk category) and for LiDAR (measured) noted by pg_ASCE and pg_LiDAR
2) the thermal coefficient of the building noted by Ct_ASCE and Ct_LiDAR
3) the thermal factor R noted by R_ASCE and R_LiDAR
4) the winter wind parameter based on location noted by W2_ASCE and W2_LiDAR
5) the building geometry: roof width, roof length, spacing between beams, tributary widths, bay width and lengths, structural steel yield stress (Fy), flexure and shear phi values, and height of the obstruction (if applicable)
6) the design loads aside from snow: live load, dead load, rain load, wind load, earthquake load, live roof load, exposure factor

This code will output comparisons of the steel tonnage for both designs, along with a trend that estimates the steel tonnage values for increasing LiDAR loads until the ASCE load = LiDAR load. The increments are set to 5 psf. 

Members are assumed to be simply supported, and the tool warns if shear governs but does not check deflection, ponding, or lateral-torsional buckling or design columns and connections, so results should be verified before use in design. This code also assesses the snow drift due to a parapet, but should be expanded to evaluate other drifting roof scenarios (roof step, RTU, gable roof, etc.)



