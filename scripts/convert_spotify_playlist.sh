#https://exportify.net/

awk -F',' '
{
    artist = $1
    gsub(/;/, ", ", artist)   # convert semicolons to comma-space
    gsub(/,/, ", ", artist)   # normalize spacing after commas

    print artist " - " $2 " - " $3 " - " $4
}' bah.csv
