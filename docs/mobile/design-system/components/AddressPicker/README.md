# AddressPicker

Adresse en RDC par cascade : Province › Ville ou territoire › Commune › Quartier.

- Chaque niveau vide le suivant quand il change.
- Kinshasa : 24 communes et 399 quartiers (référentiel `ref-quartiers-kin.js` du web) ; ailleurs, le quartier est saisi librement.
- Quartier absent : l'utilisateur tape son nom et valide.
- L'adresse complète s'affiche en dessous, sur fond `wash`, comme elle sera imprimée.
