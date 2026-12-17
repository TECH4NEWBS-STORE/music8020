FROM registry.fedoraproject.org/fedora:40
RUN dnf -y install rpm-build qt5-qtdeclarative-devel python3-pillow && dnf clean all
RUN dnf -y install qt5-qtmultimedia qt5-qtdeclarative mesa-dri-drivers && dnf clean all
